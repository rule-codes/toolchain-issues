#if os(Linux)
    import Foundation
    import Testing

    @Suite
    struct LinuxLinkDefaultsToGoldReproducer {
        static func bugFires() throws -> Bool? {
            let script = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("repro.swift")
            let program = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-158-\(ProcessInfo.processInfo.processIdentifier)")
            defer { try? FileManager.default.removeItem(at: program) }
            let build = try launch(URL(fileURLWithPath: "/usr/bin/env"), ["swiftc", script.path, "-o", program.path])
            guard build.status == 0 else {
                Issue.record("the reproducer didn't compile (exit \(build.status)):\n\(build.output.suffix(3000))")
                return nil
            }
            let result = try launch(program, [])
            print(result.output)
            switch result.status {
            case 1 where result.output.contains("gold: the bug fires"): return true
            case 0 where result.output.contains("not gold: the bug does not fire"): return false

            default:
                Issue.record("the reproducer ended without a verdict (exit \(result.status)):\n\(result.output.suffix(3000))")
                return nil
            }
        }

        static func launch(_ executable: URL, _ arguments: [String]) throws -> (status: Int32, output: String) {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }

        @Test
        func `swiftc on Linux links with the toolchain's linker`() throws {
            guard let fired = try Self.bugFires() else {
                Issue.record("no verdict: the reproduction could not be built or run here (a reason recorded above, if any, says why)")
                return
            }
            withKnownIssue("https://github.com/rule-codes/toolchain-issues/issues/158 — Linux: the driver links with ld.gold") {
                #expect(!fired)
            }
        }
    }
#endif
