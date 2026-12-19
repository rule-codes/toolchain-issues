import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// SwiftPM: when one package names a dependency at another location than the graph resolved
// for that identity ("Conflicting identity"), graph loading walks every path from the root
// (`findAllTransitiveDependencies` keeps no visited set), so its time is exponential in the
// depth of a chain of diamonds.
// The record is the issue named in ../ISSUE. The test writes a chain of diamonds of local
// packages twice, without and with one conflicting location, and runs
// `swift package show-dependencies` on each, out of process. A run that fails is recorded,
// never skipped.

@Suite
struct Reproducer {

    /// Fixed on main and release/6.5.x by swiftlang/swift-package-manager#10744; no 6.4
    /// branch has it (read on 19 December 2026).
    static var beforeFix: Bool {
        #if compiler(>=6.5)
            return false
        #else
            return true
        #endif
    }

    /// 2^18 paths to the last layer: with the bug, minutes to hours; without it, seconds.
    static let layers = 17

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func manifest(_ name: String, dependencies: [String], products: [String]) -> String {
            """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(name: "\(name)", products: [.library(name: "\(name)", targets: ["\(name)"])], \
            dependencies: [\(dependencies.joined(separator: ", "))], \
            targets: [.target(name: "\(name)", dependencies: [\(products.joined(separator: ", "))])])

            """
        }

        /// Writes the graph: layers of two packages, each taking both packages of the next
        /// layer; the root takes `a/x`, and with `conflict` the last layer takes `b/x`, which
        /// has the same identity `x` at another location.
        static func stage(_ directory: URL, conflict: Bool) throws {
            func write(_ text: String, _ path: String) throws {
                let url = directory.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
            for side in ["a", "b"] {
                try write(manifest("x", dependencies: [], products: []), "\(side)/x/Package.swift")
                try write("public let x = 0\n", "\(side)/x/Sources/x/x.swift")
            }
            for layer in 0...layers {
                for side in ["l", "r"] {
                    let name = "p\(layer)\(side)"
                    let next = ["p\(layer + 1)l", "p\(layer + 1)r"]
                    let dependencies: [String]
                    let products: [String]
                    if layer < layers {
                        dependencies = next.map { #".package(path: "../\#($0)")"# }
                        products = next.map { #".product(name: "\#($0)", package: "\#($0)")"# }
                    } else if conflict {
                        dependencies = [#".package(path: "../b/x")"#]
                        products = [#".product(name: "x", package: "x")"#]
                    } else {
                        dependencies = []
                        products = []
                    }
                    try write(manifest(name, dependencies: dependencies, products: products), "\(name)/Package.swift")
                    try write("public let v = 0\n", "\(name)/Sources/\(name)/\(name).swift")
                }
            }
            let roots = ["a/x", "p0l", "p0r"].map { #".package(path: "../\#($0)")"# }
            let products = [#".product(name: "x", package: "x")"#, #".product(name: "p0l", package: "p0l")"#, #".product(name: "p0r", package: "p0r")"#]
            try write(manifest("root", dependencies: roots, products: products), "root/Package.swift")
            try write("public let r = 0\n", "root/Sources/root/root.swift")
        }

        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-105-\(ProcessInfo.processInfo.processIdentifier)")
            // REASON: best-effort cleanup of a scratch directory.
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            let control = work.appendingPathComponent("control")
            let conflict = work.appendingPathComponent("conflict")
            do {
                try stage(control, conflict: false)
                try stage(conflict, conflict: true)
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let swift = tool("swift") else {
                Issue.record("no swift to run")
                return nil
            }
            let arguments = ["package", "show-dependencies", "--format", "flatlist"]
            let start = Date()
            let clean = run(swift, arguments, in: control.appendingPathComponent("root"), seconds: 600)
            let seconds = Date().timeIntervalSince(start)
            guard !clean.timedOut, clean.status == 0, clean.output.contains("p\(layers)r") else {
                Issue.record("the graph without a conflict did not load (exit \(clean.status)):\n\(clean.output.suffix(3000))")
                return nil
            }
            // The same graph with one conflicting location: with the bug it takes far longer
            // than the limit (each layer multiplies the time by 4 to 5); without it, about as
            // long as the control.
            let limit = max(60, 6 * seconds)
            let result = run(swift, arguments, in: conflict.appendingPathComponent("root"), seconds: limit)
            if result.timedOut { return true }
            if result.status == 0 && result.output.contains("p\(layers)r") { return false }
            Issue.record("the graph with a conflict failed (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
        }

        /// The launcher for a tool: the executable on PATH, or on macOS `xcrun <name>`.
        static func tool(_ name: String) -> (URL, [String])? {
            #if os(Windows)
                let separator: Character = ";"
                let candidates = ["\(name).exe", name]
            #else
                let separator: Character = ":"
                let candidates = [name]
            #endif
            let environment = ProcessInfo.processInfo.environment
            for directory in (environment["PATH"] ?? environment["Path"] ?? "").split(separator: separator) {
                for candidate in candidates {
                    let url = URL(fileURLWithPath: String(directory)).appendingPathComponent(candidate)
                    if FileManager.default.fileExists(atPath: url.path) && FileManager.default.isExecutableFile(atPath: url.path) {
                        return (url, [])
                    }
                }
            }
            #if os(macOS)
                return (URL(fileURLWithPath: "/usr/bin/xcrun"), [name])
            #else
                return nil
            #endif
        }

        static func run(
            _ launcher: (URL, [String]),
            _ arguments: [String],
            in directory: URL,
            seconds: Double
        )
            -> (status: Int32, output: String, timedOut: Bool)
        {
            let log = directory.appendingPathComponent("output-\(UUID().uuidString).txt")
            guard FileManager.default.createFile(atPath: log.path, contents: nil),
                let handle = try? FileHandle(forWritingTo: log)
            else { return (-1, "could not create \(log.path)", false) }
            let process = Process()
            process.executableURL = launcher.0
            process.arguments = launcher.1 + arguments
            process.currentDirectoryURL = directory
            process.environment = withToolchainRuntime(ProcessInfo.processInfo.environment)
            process.standardOutput = handle
            process.standardError = handle
            do { try process.run() } catch { return (-1, "could not launch \(launcher.0.path): \(error)", false) }
            let deadline = Date().addingTimeInterval(seconds)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            let timedOut = process.isRunning
            if timedOut { process.terminate() }
            process.waitUntilExit()
            // REASON: the log is read best-effort after the child has exited.
            // swiftlint:disable:next no_try_optional
            try? handle.close()
            let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            return (process.terminationStatus, output, timedOut)
        }
    #else
        static func bugFires() -> Bool? {
            Issue.record("this platform can't launch a tool from a test")
            return nil
        }
    #endif

    @Test
    func reproducer() {
        guard let fired = Self.bugFires() else {
            Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
            return
        }
        withKnownIssue(
            "rule-codes/toolchain-issues#105",
            { #expect(fired == false) },
            when: { Self.beforeFix }
        )
    }
}

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    /// On macOS, a program built by a toolchain other than Xcode's still loads the system's
    /// Swift runtime, so a snapshot run would test the system's runtime, not the snapshot's.
    /// When the `swiftc` on PATH belongs to such a toolchain, point the loader at its runtime.
    /// Elsewhere, and for Xcode's toolchain, the environment is returned unchanged.
    func withToolchainRuntime(_ environment: [String: String]) -> [String: String] {
        #if os(macOS)
            for directory in (environment["PATH"] ?? "").split(separator: ":") {
                let swiftc = URL(fileURLWithPath: String(directory)).appendingPathComponent("swiftc")
                guard FileManager.default.isExecutableFile(atPath: swiftc.path) else { continue }
                let resolved = swiftc.resolvingSymlinksInPath()
                guard !resolved.path.contains(".app/Contents/Developer") else { return environment }
                let runtime = resolved.deletingLastPathComponent().deletingLastPathComponent()
                    .appendingPathComponent("lib/swift/macosx")
                guard FileManager.default.fileExists(atPath: runtime.appendingPathComponent("libswiftCore.dylib").path)
                else { return environment }
                var environment = environment
                environment["DYLD_LIBRARY_PATH"] = runtime.path
                return environment
            }
        #endif
        return environment
    }
#endif
