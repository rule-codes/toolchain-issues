import Foundation
import Testing

@Suite(.serialized)
struct Reproducer {

    static func swift(_ arguments: [String], suite file: String) -> (status: Int32, output: String)? {
        let fixture = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Reproducer/Fixture")
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("issue-124-\(ProcessInfo.processInfo.processIdentifier)-\(file.prefix(3))")
        defer {
            do { try FileManager.default.removeItem(at: work) } catch {}
        }
        let layout = [
            ("Package.swift.txt", "Package.swift"),
            ("Host.swift.txt", "Sources/Host/Host.swift"),
            (file, "Tests/HostTests/Case.swift"),
        ]
        do {
            for (from, to) in layout {
                let destination = work.appendingPathComponent(to)
                try FileManager.default.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try FileManager.default.copyItem(at: fixture.appendingPathComponent(from), to: destination)
            }
        } catch {
            Issue.record("could not stage the reproduction: \(error)")
            return nil
        }
        guard let (launcher, leading) = tool("swift") else {
            Issue.record("no swift to run")
            return nil
        }
        let log = work.appendingPathComponent("output.txt")
        guard FileManager.default.createFile(atPath: log.path, contents: nil),
            let handle = FileHandle(forWritingAtPath: log.path)
        else {
            Issue.record("could not create \(log.path)")
            return nil
        }
        let process = Process()
        process.executableURL = launcher
        process.arguments = leading + arguments
        process.currentDirectoryURL = work
        process.environment = withToolchainRuntime(ProcessInfo.processInfo.environment)
        process.standardOutput = handle
        process.standardError = handle
        do { try process.run() } catch {
            Issue.record("could not launch \(launcher.path): \(error)")
            return nil
        }
        let deadline = Date().addingTimeInterval(900)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        let timedOut = process.isRunning
        if timedOut { process.terminate() }
        process.waitUntilExit()
        if timedOut {
            Issue.record("swift \(arguments.joined(separator: " ")) ran past its time limit")
            return nil
        }
        do {
            try handle.close()
            return (process.terminationStatus, try String(contentsOf: log, encoding: .utf8))
        } catch {
            Issue.record("could not read the output of swift: \(error)")
            return nil
        }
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

    static func fails(_ file: String, with marker: String) -> Bool? {
        guard let result = swift(["build", "--build-tests"], suite: file) else { return nil }
        if result.status == 0 { return false }
        if result.output.contains(marker) { return true }
        Issue.record(
            "\(file) failed without \"\(marker)\" (exit \(result.status)):\n\(result.output.suffix(3000))"
        )
        return nil
    }

    static func stillFails(_ file: String, with marker: String) {
        guard let fired = fails(file, with: marker) else { return }
        withKnownIssue("https://github.com/rule-codes/toolchain-issues/issues/124") {
            #expect(fired == false, "\(file) compiles, which Swift refuses on purpose; the top-level suite is the final form (rule-codes/Issues#271)")
        }
    }

    static func runs(_ file: String, printing marker: String) {
        guard let result = swift(["test"], suite: file) else { return }
        #expect(
            result.status == 0 && result.output.contains(marker),
            "\(file) did not compile and run (exit \(result.status)):\n\(result.output.suffix(3000))"
        )
    }

    @Test
    func `a suite in an extension of a generic type does not compile`() {
        Self.stillFails("Generic.swift.txt", with: "static stored properties not supported in generic types")
    }

    @Test
    func `a suite in an extension of a type nested in a generic type does not compile`() {
        Self.stillFails("NestedInGeneric.swift.txt", with: "static stored properties not supported in generic types")
    }

    @Test
    func `a suite in an extension of a protocol does not compile`() {
        Self.stillFails("Protocol.swift.txt", with: "cannot be nested in protocol extension")
    }

    @Test
    func `a suite in an extension of a plain struct compiles and runs`() {
        Self.runs("Control.swift.txt", printing: "ran-control")
    }

    @Test
    func `a suite in an extension of a typealias of a specialised generic type runs its tests`() {
        Self.runs("Alias.swift.txt", printing: "ran-alias")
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
