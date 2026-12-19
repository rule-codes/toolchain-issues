import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// SwiftPM's default build system (Swift Build): a no-op `swift build` costs many times what
// `--build-system native` costs on the same graph; the time goes to graph loading and
// "Planning build", not to the compiler.
// The record is the issue named in ../ISSUE. The test writes a graph of local packages
// (package i takes packages i+1, i+2 and i+3; the root executable takes P0), builds it with
// each build system, and times a no-op build of each, out of process. A build that fails is
// recorded, never skipped.

@Suite
struct Reproducer {

    /// 150 packages: on Linux with 6.4.4 a no-op takes about 10 seconds with Swift Build and
    /// 0.4 seconds with the native build system.
    static let packages = 150
    /// The bug fires when Swift Build's no-op takes more than this many times native's.
    static let factor = 5.0

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func stage(_ directory: URL) throws {
            func write(_ text: String, _ path: String) throws {
                let url = directory.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
            for index in 0..<packages {
                let next = (1...3).map { index + $0 }.filter { $0 < packages }
                let dependencies = next.map { #".package(path: "../P\#($0)")"# }.joined(separator: ", ")
                let products = next.map { #""P\#($0)""# }.joined(separator: ", ")
                try write(
                    """
                    // swift-tools-version: 6.0
                    import PackageDescription
                    let package = Package(name: "P\(index)", products: [.library(name: "P\(index)", targets: ["P\(index)"])], \
                    dependencies: [\(dependencies)], targets: [.target(name: "P\(index)", dependencies: [\(products)])])

                    """,
                    "P\(index)/Package.swift"
                )
                try write("public let v\(index) = 1\n", "P\(index)/Sources/P\(index)/P\(index).swift")
            }
            try write(
                """
                // swift-tools-version: 6.0
                import PackageDescription
                let package = Package(name: "root", dependencies: [.package(path: "../P0")], \
                targets: [.executableTarget(name: "root", dependencies: ["P0"])])

                """,
                "root/Package.swift"
            )
            try write("import P0\nprint(v0)\n", "root/Sources/root/main.swift")
        }

        /// A full build, then the time of the second of two no-op builds, with one build system.
        static func noOp(_ swift: (URL, [String]), _ system: String, in root: URL) -> Double? {
            let arguments = ["build", "--build-system", system, "--scratch-path", ".build-\(system)"]
            for _ in 0..<2 {
                let build = run(swift, arguments, in: root, seconds: 1200)
                guard !build.timedOut, build.status == 0 else {
                    Issue.record("swift build with \(system) failed (exit \(build.status)):\n\(build.output.suffix(3000))")
                    return nil
                }
            }
            let start = Date()
            let build = run(swift, arguments, in: root, seconds: 600)
            guard !build.timedOut, build.status == 0 else {
                Issue.record("the no-op build with \(system) failed (exit \(build.status)):\n\(build.output.suffix(3000))")
                return nil
            }
            return Date().timeIntervalSince(start)
        }

        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-76-\(ProcessInfo.processInfo.processIdentifier)")
            // REASON: best-effort cleanup of a scratch directory.
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try stage(work)
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let swift = tool("swift") else {
                Issue.record("no swift to run")
                return nil
            }
            let root = work.appendingPathComponent("root")
            guard let native = noOp(swift, "native", in: root),
                let swiftbuild = noOp(swift, "swiftbuild", in: root)
            else { return nil }
            print("no-op build: native \(native) s, swiftbuild \(swiftbuild) s")
            return swiftbuild > factor * max(native, 0.5)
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
            "rule-codes/toolchain-issues#76",
            { #expect(fired == false) }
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
