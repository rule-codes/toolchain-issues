import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    static let markers: [String] = [
        "IetHTrzo_yts5Error_pIegHTrzo_TR",
        "throw operand type does not match error result type of function",
    ]

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func bugFires() -> Bool? {
            let source = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Reproducer/Repro.swift.txt")
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-93-\(ProcessInfo.processInfo.processIdentifier)")
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: work.appendingPathComponent("repro.swift"))
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let launcher = tool("swiftc") else {
                Issue.record("no swiftc to run")
                return nil
            }
            let arguments = testingFlags(swiftc: launcher.0) + ["-c", "-parse-as-library", "repro.swift", "-o", "repro.o"]
            let result = run(launcher, arguments, in: work, seconds: 600)
            if result.timedOut {
                Issue.record("swiftc ran past its time limit")
                return nil
            }
            if markers.contains(where: result.output.contains) { return true }
            if result.status == 0 { return false }
            Issue.record("swiftc failed without the record's markers (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
        }

        static func testingFlags(swiftc: URL) -> [String] {
            #if os(Windows)
                guard let sdk = ProcessInfo.processInfo.environment["SDKROOT"] else { return [] }
                let library = URL(fileURLWithPath: sdk).deletingLastPathComponent().deletingLastPathComponent()
                    .appendingPathComponent("Library")
                // swiftlint:disable:next no_try_optional
                let folders = (try? FileManager.default.contentsOfDirectory(atPath: library.path)) ?? []
                guard let testing = folders.first(where: { $0.hasPrefix("Testing") }) else { return [] }
                return [
                    "-I", library.appendingPathComponent("\(testing)/usr/lib/swift/windows").path,
                    "-plugin-path", swiftc.deletingLastPathComponent().path,
                ]
            #elseif os(macOS)
                func found(_ arguments: [String]) -> URL? {
                    let result = run(
                        (URL(fileURLWithPath: "/usr/bin/xcrun"), []),
                        arguments,
                        in: FileManager.default.temporaryDirectory,
                        seconds: 60
                    )
                    let path = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                    return result.status == 0 ? URL(fileURLWithPath: path) : nil
                }
                guard let platform = found(["--sdk", "macosx", "--show-sdk-platform-path"]),
                    let compiler = found(["--find", "swiftc"])
                else { return [] }
                return [
                    "-F", platform.appendingPathComponent("Developer/Library/Frameworks").path,
                    "-plugin-path",
                    compiler.deletingLastPathComponent().deletingLastPathComponent()
                        .appendingPathComponent("lib/swift/host/plugins/testing").path,
                ]
            #else
                return []
            #endif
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
            "rule-codes/toolchain-issues#93",
            { #expect(fired == false) },
            when: { true }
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
