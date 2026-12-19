import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// SILGen fails an assertion in the `SILFunctionType` constructor ("interface type of result
// should not contain context archetypes") when a closure literal that does not spell `throws`
// is passed where a local function takes `(T) throws(Failure<T>) -> Void`, with `T` the outer
// function's generic parameter and `Failure<T>` a generic error type.
// The record is the issue named in ../ISSUE; the reproduction is
// Sources/Reproducer/Repro.swift.txt, compiled out of process with `-emit-silgen`.
// The failure is an assertion, so it fires only on a toolchain built with assertions (the
// Windows releases, the snapshots, the nightly leg). A release toolchain without assertions
// (Linux, Xcode) compiles it, and there the harness states that the test does not apply.
// An outcome that is neither the crash nor a clean compile or diagnostic is recorded, never
// skipped: the bug changed.

@Suite
struct Reproducer {

    /// The bug: the assertion in the `SILFunctionType` constructor.
    static let markers = ["interface type of result should not contain context archetypes"]

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func silgen(_ file: String) -> [String] {
            ["-emit-silgen", "-parse-as-library", file, "-o", "out.sil"]
        }

        /// LLVM registers `-debug-only` only in a build with assertions; a build without them
        /// rejects it as an unknown argument.
        static func assertionsProbe(_ file: String) -> [String] {
            ["-typecheck", "-parse-as-library", "-Xllvm", "-debug-only=none", file]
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
                .appendingPathComponent("issue-77-\(ProcessInfo.processInfo.processIdentifier)")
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
            // Not applicable: the bug is an assertion, which a toolchain without assertions does
            // not check. The probe type-checks a one-line program.
            let probe = run(swiftc, assertionsProbe("control.swift"), in: work, seconds: 600)
            if probe.output.contains("Unknown command line argument") {
                return .notApplicable("this toolchain is built without assertions")
            }
            if probe.status != 0 {
                Issue.record("the assertions probe failed (exit \(probe.status)):\n\(probe.output.suffix(1000))")
                return nil
            }
            let result = run(swiftc, silgen("repro.swift"), in: work, seconds: 600)
            if result.timedOut {
                Issue.record("swiftc ran past its time limit")
                return nil
            }
            if markers.allSatisfy(result.output.contains) {
                return .tested(fired: true)
            }
            // Fixed: the program compiles.
            if result.status == 0 {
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
                // The one stated exception: a toolchain without assertions cannot show an assertion.
                print("not applicable: \(reason)")

            case .tested(let fired):
                withKnownIssue("rule-codes/toolchain-issues#77") {
                    #expect(fired == false)
                } when: {
                    isBeforeFix()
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

/// On main this bug no longer fires: it compiles on swift-DEVELOPMENT-SNAPSHOT-2026-11-01-a and
/// on swift-DEVELOPMENT-SNAPSHOT-2026-12-11-a (Swift 6.6-dev e1de4d705f1c0d5), both with
/// assertions. It stays a known issue on the toolchains before 6.5, so a leg with assertions on
/// 6.4 keeps the evidence and the nightly leg turns red if the bug comes back.
func isBeforeFix() -> Bool {
    #if compiler(>=6.5)
        return false
    #else
        return true
    #endif
}
