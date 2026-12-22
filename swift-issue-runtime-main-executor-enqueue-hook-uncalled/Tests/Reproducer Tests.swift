import Foundation
import Testing

@Suite
struct Reproducer {

    enum Verdict {
        case tested(fired: Bool)
        case notApplicable(String)
    }

    static func verdict() -> Verdict? {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Reproducer/Repro.swift.txt")
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("issue-95-\(ProcessInfo.processInfo.processIdentifier)")
        defer {
            do { try FileManager.default.removeItem(at: work) } catch {}
        }
        #if os(Windows)
            let program = work.appendingPathComponent("repro.exe")
        #else
            let program = work.appendingPathComponent("repro")
        #endif
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: work.appendingPathComponent("main.swift"))
        } catch {
            Issue.record("could not stage the reproduction: \(error)")
            return nil
        }
        guard let (swiftc, leading) = tool("swiftc") else {
            Issue.record("no swiftc to run")
            return nil
        }
        let compile = run(
            swiftc,
            leading + ["-O", "-swift-version", "6", "main.swift", "-o", program.path],
            in: work
        )
        guard compile.status == 0 else {
            Issue.record("the reproduction did not compile (exit \(compile.status)):\n\(compile.output.suffix(3000))")
            return nil
        }
        var environment = ProcessInfo.processInfo.environment
        environment["SWIFT_BACKTRACE"] = "enable=no"
        let result = run(program, [], in: work, environment: withToolchainRuntime(environment))
        if result.status == 3, result.output.contains("missing: ") {
            #if os(Windows)
                return .notApplicable(result.output)
            #else
                Issue.record("no verdict: the runtime should export the hooks here:\n\(result.output)")
                return nil
            #endif
        }
        let words = result.output.split(whereSeparator: \.isWhitespace)
        guard result.status == 0, words.count == 4, words[0] == "main", words[2] == "global",
            let main = Int(words[1]), let global = Int(words[3])
        else {
            Issue.record("the program did not print its two counts (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
        }
        if global > 0, main == 0 {
            return .tested(fired: true)
        }
        if global > 0, main >= 30 {
            return .tested(fired: false)
        }
        Issue.record("neither the bug nor a count for each of the 30 hops: \(result.output)")
        return nil
    }

    static func tool(_ name: String) -> (URL, [String])? {
        #if os(Windows)
            let separator: Character = ";"
            let candidate = "\(name).exe"
        #else
            let separator: Character = ":"
            let candidate = name
        #endif
        let environment = ProcessInfo.processInfo.environment
        for directory in (environment["PATH"] ?? environment["Path"] ?? "").split(separator: separator) {
            let url = URL(fileURLWithPath: String(directory)).appendingPathComponent(candidate)
            if FileManager.default.isExecutableFile(atPath: url.path) {
                return (url, [])
            }
        }
        #if os(macOS)
            return (URL(fileURLWithPath: "/usr/bin/xcrun"), [name])
        #else
            return nil
        #endif
    }

    static func run(
        _ executable: URL,
        _ arguments: [String],
        in directory: URL,
        environment: [String: String]? = nil
    ) -> (status: Int32, output: String) {
        let log = directory.appendingPathComponent("output-\(UUID().uuidString).txt")
        guard FileManager.default.createFile(atPath: log.path, contents: nil),
            let handle = FileHandle(forWritingAtPath: log.path)
        else { return (-1, "could not create \(log.path)") }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        if let environment { process.environment = environment }
        process.standardOutput = handle
        process.standardError = handle
        do { try process.run() } catch { return (-1, "could not launch \(executable.path): \(error)") }
        let deadline = Date().addingTimeInterval(600)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if process.isRunning { process.terminate() }
        process.waitUntilExit()
        do {
            try handle.close()
            return (process.terminationStatus, try String(contentsOf: log, encoding: .utf8))
        } catch {
            return (-1, "could not read the output of \(executable.path): \(error)")
        }
    }

    @Test
    func reproducer() {
        switch Self.verdict() {
        case nil:
            Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")

        case .notApplicable(let reason):
            print("not applicable: \(reason)")

        case .tested(let fired):
            withKnownIssue("rule-codes/toolchain-issues#95") {
                #expect(fired == false)
            }
        }
    }
}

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
