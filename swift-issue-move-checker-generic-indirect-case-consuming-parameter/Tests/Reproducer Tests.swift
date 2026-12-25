import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct MoveCheckerGenericIndirectCaseReproducer {
    static func bugFires() -> Bool? {
        #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
            let here = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            let source = here.appendingPathComponent("Sources/Reproducer/Crash.swift.txt")
            let identifier = ProcessInfo.processInfo.processIdentifier
            let staged = FileManager.default.temporaryDirectory
                .appendingPathComponent("move-checker-generic-indirect-case-\(identifier).swift")
            let object = FileManager.default.temporaryDirectory
                .appendingPathComponent("move-checker-generic-indirect-case-\(identifier).o")
            defer {
                try? FileManager.default.removeItem(at: staged)
                try? FileManager.default.removeItem(at: object)
            }
            do {
                try? FileManager.default.removeItem(at: staged)
                try FileManager.default.copyItem(at: source, to: staged)
            } catch {
                Issue.record("could not stage \(source.path): \(error)")
                return nil
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["swiftc", "-c", staged.path, "-o", object.path]
            let output = Pipe()
            process.standardError = output
            process.standardOutput = output
            do {
                resolveEnv(process)
                try process.run()
            } catch {
                Issue.record("could not run swiftc: \(error)")
                return nil
            }
            let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            process.waitUntilExit()

            if process.terminationReason == .exit, process.terminationStatus == 0 {
                return false
            }
            if text.contains("While running pass") && text.contains("\"MoveOnlyChecker\"") {
                return true
            }
            Issue.record("swiftc failed without the record's markers (exit \(process.terminationStatus)):\n\(text.suffix(3000))")
            return nil
        #else
            return nil
        #endif
    }

    @Test
    func reproducer() {
        guard let fired = Self.bugFires() else {
            Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
            return
        }

        withKnownIssue(
            "https://github.com/rule-codes/toolchain-issues/issues/148: MoveOnlyChecker crashes on a consumed generic enum with an indirect case",
            { #expect(fired == false) },
            when: { Self.beforeFix }
        )
    }

    static var beforeFix: Bool {
        #if compiler(>=6.6)
            return false
        #else
            return true
        #endif
    }
}

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    func resolveEnv(_ process: Process) {
        #if os(Windows)
            guard process.executableURL?.path.hasSuffix("/usr/bin/env") == true,
                let arguments = process.arguments, let name = arguments.first
            else { return }
            let path = ProcessInfo.processInfo.environment["Path"] ?? ProcessInfo.processInfo.environment["PATH"] ?? ""
            for directory in path.split(separator: ";") {
                let candidate = URL(fileURLWithPath: String(directory))
                    .appendingPathComponent(name.hasSuffix(".exe") ? name : "\(name).exe")
                if FileManager.default.fileExists(atPath: candidate.path) {
                    process.executableURL = candidate
                    process.arguments = Array(arguments.dropFirst())
                    return
                }
            }
        #endif
    }
#endif
