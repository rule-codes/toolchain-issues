import Foundation
import Testing

@Suite
struct Reproducer {

    static let runs = 40

    static var beforeFix: Bool {
        #if compiler(>=6.5)
            return false
        #else
            return true
        #endif
    }

    static func bugFires() -> Bool? {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Reproducer/Repro.swift.txt")
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("issue-108-\(ProcessInfo.processInfo.processIdentifier)")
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
            try FileManager.default.copyItem(at: source, to: work.appendingPathComponent("repro.swift"))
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
            leading + ["-Onone", "-parse-as-library", "-swift-version", "6", "repro.swift", "-o", program.path],
            in: work
        )
        guard compile.status == 0 else {
            Issue.record("the reproduction did not compile (exit \(compile.status)):\n\(compile.output.suffix(3000))")
            return nil
        }
        var environment = ProcessInfo.processInfo.environment
        environment["SWIFT_BACKTRACE"] = "enable=no"
        environment = withToolchainRuntime(environment)
        for _ in 0..<runs {
            guard let fired = fires(program, in: work, environment: environment) else { return nil }
            if fired { return true }
        }
        return false
    }

    static func fires(_ program: URL, in work: URL, environment: [String: String]) -> Bool? {
        let result = run(program, [], in: work, environment: environment, seconds: 60)
        #if os(Windows)
            let crashed = UInt32(bitPattern: result.status) == 0xC000_0005
        #else
            let crashed = result.reason == .uncaughtSignal && !result.timedOut
        #endif
        if crashed || result.output.contains("SWIFT TASK CONTINUATION MISUSE") { return true }
        if !result.timedOut, result.status == 0,
            result.output.split(whereSeparator: \.isWhitespace) == ["guard", "7"]
        {
            return false
        }
        Issue.record(
            "neither the bug nor a clean run (exit \(result.status), timed out: \(result.timedOut)):\n\(result.output.suffix(3000))"
        )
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
        environment: [String: String]? = nil,
        seconds: Double = 600
    ) -> (status: Int32, reason: Process.TerminationReason, timedOut: Bool, output: String) {
        let log = directory.appendingPathComponent("output-\(UUID().uuidString).txt")
        guard FileManager.default.createFile(atPath: log.path, contents: nil),
            let handle = FileHandle(forWritingAtPath: log.path)
        else { return (-1, .exit, false, "could not create \(log.path)") }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        if let environment { process.environment = environment }
        process.standardOutput = handle
        process.standardError = handle
        do { try process.run() } catch { return (-1, .exit, false, "could not launch \(executable.path): \(error)") }
        let deadline = Date().addingTimeInterval(seconds)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        let timedOut = process.isRunning
        if timedOut { process.terminate() }
        process.waitUntilExit()
        do {
            try handle.close()
            return (process.terminationStatus, process.terminationReason, timedOut, try String(contentsOf: log, encoding: .utf8))
        } catch {
            return (-1, .exit, false, "could not read the output of \(executable.path): \(error)")
        }
    }

    @Test
    func reproducer() {
        guard let fired = Self.bugFires() else {
            Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
            return
        }
        #if os(Windows)
            if Self.beforeFix, !fired {
                print("not applicable: the early release does not end the program on Windows (\(Self.runs) clean runs)")
                return
            }
        #endif
        withKnownIssue(
            "rule-codes/toolchain-issues#108",
            { #expect(fired == false) },
            when: { Self.beforeFix }
        )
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
