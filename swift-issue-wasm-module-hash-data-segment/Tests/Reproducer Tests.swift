import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// WebAssembly: every Swift object file carries the `.swift_modhash` section (the hash kept for
// incremental LLVM code generation) as an ordinary data segment, which `wasm-ld --strip-all`
// cannot remove, so the linked module loads it.
// The record is the issue named in ../ISSUE; the reproduction is
// Sources/Reproducer/Repro.swift.txt, compiled out of process to a wasm32 object file with
// Embedded Swift. A failure to compile is recorded, never skipped.

@Suite
struct Reproducer {

    /// Fixed on main by swiftlang/swift#94880 (3 December 2026), after the 6.5 branch; no 6.4
    /// toolchain has the fix. From 6.5 on, the section in the object is a failure to look at.
    static var beforeFix: Bool {
        #if compiler(>=6.5)
            return false
        #else
            return true
        #endif
    }

    /// The bug: the object file names the section.
    static let marker = Data(".swift_modhash".utf8)
    /// What shows the program was compiled at all: the mangled name of `f`.
    static let function = Data("$e1B1fSiyF".utf8)

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static let arguments = [
            "-enable-experimental-feature", "Embedded", "-wmo", "-O", "-parse-as-library", "-module-name", "B",
            "-target", "wasm32-unknown-none-wasm", "-c", "repro.swift", "-o", "repro.o",
        ]

        enum Verdict {
            case tested(fired: Bool)
            case notApplicable(String)
        }

        static func verdict() -> Verdict? {
            let source = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Reproducer/Repro.swift.txt")
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-73-\(ProcessInfo.processInfo.processIdentifier)")
            // REASON: best-effort cleanup of a scratch directory.
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: work.appendingPathComponent("repro.swift"))
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let swiftc = tool("swiftc") else {
                Issue.record("no swiftc to run")
                return nil
            }
            let result = run(swiftc, arguments, in: work, seconds: 600)
            if result.timedOut {
                Issue.record("swiftc ran past its time limit")
                return nil
            }
            // Not applicable: Embedded Swift for wasm32 needs its own standard library, which
            // some toolchains (Xcode's, Windows') do not ship.
            if result.status != 0 {
                return .notApplicable("this toolchain cannot compile Embedded Swift for wasm32 (exit \(result.status)):\n\(result.output.suffix(1000))")
            }
            guard let object = try? Data(contentsOf: work.appendingPathComponent("repro.o")),
                object.range(of: function) != nil
            else {
                Issue.record("swiftc wrote no object file that holds f")
                return nil
            }
            return .tested(fired: object.range(of: marker) != nil)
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
                // standard library for wasm32 (Xcode's, Windows'). The Linux toolchain ships it, so
                // there a failed compile is a fault of the leg and is recorded.
                #if os(Linux)
                    Issue.record("no verdict: the Linux toolchain should compile Embedded Swift for wasm32, and did not: \(reason)")
                #else
                    print("not applicable: \(reason)")
                #endif

            case .tested(let fired):
                withKnownIssue(
                    "rule-codes/toolchain-issues#73",
                    { #expect(fired == false) },
                    when: { Self.beforeFix }
                )
            }
        }
    #else
        @Test
        func reproducer() {
            Issue.record("this platform can't launch a tool from a test")
        }
    #endif
}
