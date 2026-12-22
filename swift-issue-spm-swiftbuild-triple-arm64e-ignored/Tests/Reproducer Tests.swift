import Testing

#if os(macOS)
    import Foundation
#endif

@Suite
struct Reproducer {

    #if os(macOS)
        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-116-\(ProcessInfo.processInfo.processIdentifier)")
            defer {
                do { try FileManager.default.removeItem(at: work) } catch {}
            }
            let files: [String: String] = [
                "Package.swift": """
                // swift-tools-version: 6.0
                import PackageDescription
                let package = Package(name: "tiny", targets: [.executableTarget(name: "tiny")])

                """,
                "Sources/tiny/main.swift": """
                print("hi")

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
            let build = run(
                ["swift", "build", "--build-system", "swiftbuild", "--triple", "arm64e-apple-macosx15.0", "--scratch-path", ".b"],
                in: work,
                seconds: 900
            )
            guard !build.timedOut, build.status == 0 else {
                Issue.record("the build did not succeed (exit \(build.status)):\n\(build.output.suffix(3000))")
                return nil
            }
            let lipo = run(["xcrun", "lipo", "-archs", ".b/out/Products/Debug/tiny"], in: work, seconds: 60)
            guard !lipo.timedOut, lipo.status == 0 else {
                Issue.record("lipo could not read the binary (exit \(lipo.status)):\n\(lipo.output.suffix(3000))")
                return nil
            }
            let architectures = Set(lipo.output.split(whereSeparator: \.isWhitespace).map(String.init))
            if architectures == ["x86_64", "arm64"] { return true }
            if architectures == ["arm64e"] { return false }
            Issue.record("the binary holds neither the record's architectures nor arm64e alone: \(lipo.output)")
            return nil
        }

        static func run(
            _ command: [String],
            in directory: URL,
            seconds: Double
        )
            -> (status: Int32, output: String, timedOut: Bool)
        {
            let log = directory.appendingPathComponent("output-\(UUID().uuidString).txt")
            let handle: FileHandle
            do {
                try Data().write(to: log)
                handle = try FileHandle(forWritingTo: log)
            } catch {
                return (-1, "could not create \(log.path): \(error)", false)
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = command
            process.currentDirectoryURL = directory
            process.standardOutput = handle
            process.standardError = handle
            do { try process.run() } catch { return (-1, "could not launch \(command): \(error)", false) }
            let deadline = Date().addingTimeInterval(seconds)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            let timedOut = process.isRunning
            if timedOut { process.terminate() }
            process.waitUntilExit()
            let output: String
            do {
                try handle.close()
                output = try String(contentsOf: log, encoding: .utf8)
            } catch {
                output = "could not read \(log.path): \(error)"
            }
            return (process.terminationStatus, output, timedOut)
        }
    #endif

    @Test
    func reproducer() {
        #if os(macOS)
            guard let fired = Self.bugFires() else {
                Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
                return
            }
            withKnownIssue(
                "rule-codes/toolchain-issues#116",
                { #expect(fired == false) }
            )
        #else
            print("not applicable: `--triple arm64e-apple-macosx` and `lipo` exist only on macOS")
        #endif
    }
}
