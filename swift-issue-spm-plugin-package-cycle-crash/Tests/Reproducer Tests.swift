import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    static var beforeFix: Bool {
        #if compiler(>=6.5)
            return false
        #else
            return true
        #endif
    }

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func stage(_ directory: URL, plugin: Bool) throws {
            func write(_ text: String, _ path: String) throws {
                let url = directory.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: url, atomically: false, encoding: .utf8)
            }
            try write(
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "a",
                    products: [
                        .library(name: "Environment", targets: ["Environment"]),
                        .library(name: "EnvironmentTest", targets: ["EnvironmentTest"]),
                    ],
                    dependencies: [.package(path: "../b")],
                    targets: [
                        .target(name: "Environment"),
                        .target(name: "EnvironmentTest", dependencies: [.product(name: "Test", package: "b")]),
                    ]
                )

                """,
                "a/Package.swift"
            )
            try write(
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "b",
                    products: [
                        .library(name: "Test", targets: ["Test"]),
                        .library(name: "Runner", targets: ["Runner"]),
                    ],
                    dependencies: [.package(path: "../a")],
                    targets: [
                        .target(name: "Test"),
                        .target(name: "Runner", dependencies: [.product(name: "Environment", package: "a")]),
                    ]
                )

                """,
                "b/Package.swift"
            )
            let plugins = plugin ? #", plugins: [.plugin(name: "G")]"# : ""
            let declaration = plugin ? #".plugin(name: "G", capability: .buildTool()),"# : ""
            try write(
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "p",
                    dependencies: [.package(path: "../a")],
                    targets: [
                        .target(name: "T", dependencies: [.product(name: "Environment", package: "a")]\(plugins)),
                        \(declaration)
                    ]
                )

                """,
                "p/Package.swift"
            )
            for target in ["a/Sources/Environment", "a/Sources/EnvironmentTest", "b/Sources/Test", "b/Sources/Runner", "p/Sources/T"] {
                try write("public let value = 0\n", "\(target)/Value.swift")
            }
            if plugin {
                try write(
                    """
                    import PackagePlugin
                    @main struct G: BuildToolPlugin {
                        func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] { [] }
                    }

                    """,
                    "p/Plugins/G/G.swift"
                )
            }
        }

        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-119-\(ProcessInfo.processInfo.processIdentifier)")
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            let subject = work.appendingPathComponent("subject")
            let control = work.appendingPathComponent("control")
            do {
                try stage(subject, plugin: true)
                try stage(control, plugin: false)
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let swift = tool("swift") else {
                Issue.record("no swift to run")
                return nil
            }
            let result = run(swift, ["build"], in: subject.appendingPathComponent("p"), seconds: 900)
            if !result.timedOut && !result.crashed && result.status == 0 { return false }
            if !result.timedOut && !result.crashed && result.output.contains("cyclic dependency between packages") {
                return false
            }
            let silent = !result.output.contains("error:")
            guard !result.timedOut, silent, result.crashed || result.status == 1 || result.status < 0 else {
                Issue.record("the build failed another way (exit \(result.status), timed out: \(result.timedOut)):\n\(result.output.suffix(3000))")
                return nil
            }
            let clean = run(swift, ["build"], in: control.appendingPathComponent("p"), seconds: 900)
            guard !clean.timedOut, !clean.crashed, clean.status == 0 else {
                Issue.record("the graph without the plugin did not build (exit \(clean.status)):\n\(clean.output.suffix(3000))")
                return nil
            }
            return true
        }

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
            -> (status: Int32, crashed: Bool, output: String, timedOut: Bool)
        {
            let log = directory.appendingPathComponent("output-\(UUID().uuidString).txt")
            guard FileManager.default.createFile(atPath: log.path, contents: nil),
                let handle = try? FileHandle(forWritingTo: log)
            else { return (-1, false, "error: could not create \(log.path)", false) }
            let process = Process()
            process.executableURL = launcher.0
            process.arguments = launcher.1 + arguments
            process.currentDirectoryURL = directory
            process.environment = withToolchainRuntime(ProcessInfo.processInfo.environment)
            process.standardOutput = handle
            process.standardError = handle
            do { try process.run() } catch { return (-1, false, "error: could not launch \(launcher.0.path): \(error)", false) }
            let deadline = Date().addingTimeInterval(seconds)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            let timedOut = process.isRunning
            if timedOut { process.terminate() }
            process.waitUntilExit()
            // swiftlint:disable:next no_try_optional
            try? handle.close()
            let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            return (process.terminationStatus, process.terminationReason == .uncaughtSignal, output, timedOut)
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
            "rule-codes/toolchain-issues#119",
            { #expect(fired == false) },
            when: { Self.beforeFix }
        )
    }
}

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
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
