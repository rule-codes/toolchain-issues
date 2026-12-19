import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// Embedded Swift: a top-level `await`, compiled for a bare-metal target that has no Embedded
// `_Concurrency` module, gets the correct missing-module error and then aborts `swift-frontend`
// while it lowers the module to SIL, instead of stopping after the error.
// The record is the issue named in ../ISSUE; the reproduction is
// Sources/Reproducer/Repro.swift.txt, compiled out of process for `armv7em-none-none-eabi`.
// An outcome that is neither the crash nor a clean compile or diagnostic is recorded, never
// skipped: the bug changed.

@Suite
struct Reproducer {

    /// The bug: after the missing-module error, the frontend crashes while lowering the module to SIL.
    /// The error comes first; then either the failed assertion or the stack dump, since some
    /// containers print the assertion and abort without a stack dump.
    static let error = "could not find module '_Concurrency'"
    static let crashes = ["computeStorage", "ASTLoweringRequest"]

    /// A bare-metal target for which the toolchains ship the Embedded standard library but no
    /// Embedded `_Concurrency` module.
    static let target = "armv7em-none-none-eabi"

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func embedded(_ file: String) -> [String] {
            ["-target", target, "-enable-experimental-feature", "Embedded", "-wmo", "-module-name", "R", "-c", file, "-o", "out.o"]
        }

        enum Verdict {
            case tested(fired: Bool)
            case notApplicable(String)
        }

        static func verdict() -> Verdict? {
            let source = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Reproducer/Repro.swift.txt")
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-87-\(ProcessInfo.processInfo.processIdentifier)")
            // REASON: best-effort cleanup of a scratch directory.
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: work.appendingPathComponent("repro.swift"))
                try "let x = 1\n".write(to: work.appendingPathComponent("control.swift"), atomically: true, encoding: .utf8)
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let swiftc = tool("swiftc") else {
                Issue.record("no swiftc to run")
                return nil
            }
            // Not applicable: Embedded Swift needs its own standard library for the target, which
            // some toolchains (Xcode's, Windows') do not ship. The control is a one-line program.
            let control = run(swiftc, embedded("control.swift"), in: work, seconds: 600)
            if control.status != 0 {
                return .notApplicable("this toolchain cannot compile Embedded Swift for \(target):\n\(control.output.suffix(1000))")
            }
            let result = run(swiftc, embedded("repro.swift"), in: work, seconds: 600)
            if result.timedOut {
                Issue.record("swiftc ran past its time limit")
                return nil
            }
            if result.output.contains(error) && crashes.contains(where: result.output.contains) {
                return .tested(fired: true)
            }
            // Not applicable: with an Embedded `_Concurrency` module for the target there is no
            // missing-module error, so the trigger is gone.
            if result.status == 0 {
                return .notApplicable("this toolchain ships Embedded _Concurrency for \(target)")
            }
            // Fixed: the compiler stops after the missing-module error.
            if result.status == 1 && result.output.contains(error) && !result.output.contains("Stack dump") {
                return .tested(fired: false)
            }
            Issue.record("swiftc failed differently (exit \(result.status)):\n\(result.output.suffix(3000))")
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
            // swiftlint:disable:next no_try_optional
            try? handle.close()
            let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            return (process.terminationStatus, output, timedOut)
        }

        @Test
        func reproducer() {
            switch Self.verdict() {
            case nil:
                Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")

            case .notApplicable(let reason):
                // The one stated exception, only where the platform's toolchain ships no Embedded
                // standard library (Xcode's, Windows'). The Linux toolchain ships it without
                // `_Concurrency` for this target, so there this outcome means the bug changed.
                #if os(Linux)
                    Issue.record("no verdict: on Linux the toolchain should ship Embedded Swift without _Concurrency for this target: \(reason)")
                #else
                    print("not applicable: \(reason)")
                #endif

            case .tested(let fired):
                withKnownIssue("rule-codes/toolchain-issues#87") {
                    #expect(fired == false)
                } when: {
                    true
                }
            }
        }
    #else
        @Test
        func reproducer() {
            Issue.record("this platform can't launch a tool from a test")
        }
    #endif
}
