import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// With SwiftPM's default build system (`swiftbuild`), a toolset's `swiftCompiler.extraCLIOptions` reach
// a package's host macro target; with `--build-system native` they do not. The record is the issue
// named in ../ISSUE. The test stages the smallest package with a macro target and builds it with both
// build systems. A build that is neither the record's failure nor a clean build is recorded, never skipped.

@Suite
struct Reproducer {

    static let message = "a destination-only flag reached the host macro target"

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-85-\(ProcessInfo.processInfo.processIdentifier)")
            // REASON: best-effort cleanup of a scratch directory.
            defer { try? FileManager.default.removeItem(at: work) }
            let files: [String: String] = [
                "Package.swift": """
                // swift-tools-version: 6.0
                import CompilerPluginSupport
                import PackageDescription

                let package = Package(
                    name: "P",
                    targets: [
                        .macro(name: "M"),
                        .target(name: "L", dependencies: ["M"]),
                    ]
                )
                """,
                "Sources/M/M.swift": """
                #if DESTINATION_ONLY
                #error("a destination-only flag reached the host macro target")
                #endif
                @main struct M { static func main() {} }
                """,
                "Sources/L/L.swift": """
                #if !DESTINATION_ONLY
                #error("the flag did not reach the destination target")
                #endif
                public let l = 0
                """,
                "toolset.json": """
                { "schemaVersion": "1.0", "swiftCompiler": { "extraCLIOptions": ["-DDESTINATION_ONLY"] } }
                """,
            ]
            do {
                for (path, text) in files {
                    let url = work.appendingPathComponent(path)
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try text.write(to: url, atomically: true, encoding: .utf8)
                }
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let launcher = tool("swift") else {
                Issue.record("no swift to run")
                return nil
            }
            let native = run(launcher, ["build", "--build-system", "native", "--toolset", "toolset.json"], in: work, seconds: 900)
            guard !native.timedOut, native.status == 0 else {
                Issue.record("the native build, the control, did not succeed (exit \(native.status)):\n\(native.output.suffix(3000))")
                return nil
            }
            let swiftbuild = run(launcher, ["build", "--build-system", "swiftbuild", "--toolset", "toolset.json"], in: work, seconds: 900)
            if !swiftbuild.timedOut, swiftbuild.status != 0, swiftbuild.output.contains(message) { return true }
            if !swiftbuild.timedOut, swiftbuild.status == 0 { return false }
            Issue.record("the swiftbuild build neither failed with the record's message nor succeeded (exit \(swiftbuild.status)):\n\(swiftbuild.output.suffix(3000))")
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
            process.standardOutput = handle
            process.standardError = handle
            do { try process.run() } catch { return (-1, "could not launch \(launcher.0.path): \(error)", false) }
            let deadline = Date().addingTimeInterval(seconds)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            let timedOut = process.isRunning
            if timedOut { process.terminate() }
            process.waitUntilExit()
            // REASON: the log is read best-effort after the child has exited.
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
            "rule-codes/toolchain-issues#85",
            { #expect(!fired) },
            when: { true }
        )
    }
}
