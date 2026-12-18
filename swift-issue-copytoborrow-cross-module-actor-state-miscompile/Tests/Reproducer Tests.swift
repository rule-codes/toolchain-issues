import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// With CopyToBorrowOptimization, a client built with -O -wmo against a library built
// with -O -wmo borrows a class field of a ~Copyable struct instead of copying it,
// then passes the struct to a consuming method. The class instance is freed while
// the client still uses it, and its deinit flag shows that. The two modules need
// their own flags, so they are built and run OUT OF PROCESS.
//
// Fixed on main (swiftlang/swift#94112); on 6.4.3 it fires on Linux as well as
// macOS, so `when:` is every toolchain before 6.5. The test stays green while the
// early release happens and flips red once it stops.

// swiftlint:disable no_try_optional

@Suite
struct CopyToBorrowCrossModuleActorStateMiscompileReproducer {

    static let runs = 5

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func run(_ arguments: [String], in directory: URL) -> (status: Int32, output: String)? {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = arguments
            process.currentDirectoryURL = directory
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            resolveEnv(process)
            do { try process.run() } catch { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        }
    #endif

    /// `true` when an iteration read stale actor state, `false` when every
    /// iteration of every run was correct, `nil` when inconclusive.
    static func bugFires() -> Bool? {
        #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
            let reproducer = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()  // Tests/
                .deletingLastPathComponent()  // issue root
                .appendingPathComponent("Sources/Reproducer")

            let pid = ProcessInfo.processInfo.processIdentifier
            let work = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("copytoborrow-actor-state-test-\(pid)")
            try? FileManager.default.removeItem(at: work)
            defer { try? FileManager.default.removeItem(at: work) }
            guard
                (try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)) != nil,
                (try? FileManager.default.copyItem(
                    at: reproducer.appendingPathComponent("BugLib.swift.txt"),
                    to: work.appendingPathComponent("BugLib.swift")
                )) != nil,
                (try? FileManager.default.copyItem(
                    at: reproducer.appendingPathComponent("BugTest.swift.txt"),
                    to: work.appendingPathComponent("main.swift")
                )) != nil
            else { return nil }

            // Windows runs a program by its full name, .exe included; env does not look in the folder.
            #if os(Windows)
                let executable = "BugTest.exe"
            #else
                let executable = "BugTest"
            #endif
            let library = [
                "swiftc", "-O", "-wmo", "-swift-version", "6", "-parse-as-library",
                "-module-name", "BugLib",
                "-emit-module", "-emit-module-path", "BugLib.swiftmodule",
                "-emit-object", "-o", "BugLib.o", "BugLib.swift",
            ]
            let client = [
                "swiftc", "-O", "-wmo", "-swift-version", "6",
                "-module-name", "BugTest", "-I", ".",
                "main.swift", "BugLib.o", "-o", executable,
            ]
            for step in [library, client] {
                guard let result = run(step, in: work) else { return nil }
                guard result.status == 0 else {
                    // Assertions builds reject the client in the SIL verifier before the
                    // miscompile can run; that defect is rule-codes/toolchain-issues#38, with its own folder.
                    if result.output.contains("Found verification error when verifying before lowering ownership") {
                        Issue.record("no verdict: an assertions toolchain rejects the client in the SIL verifier (rule-codes/toolchain-issues#38)")
                        return nil
                    }
                    Issue.record("a build step failed (exit \(result.status)):\n\(result.output.suffix(3000))")
                    return nil
                }
            }

            var wrong = 0
            var clean = 0
            for _ in 0..<runs {
                guard let result = run([work.appendingPathComponent(executable).path], in: work), result.status == 0 else { continue }
                let bugLines = result.output.split(separator: "\n").filter { $0.hasPrefix("BUG") }.count
                wrong += bugLines
                if bugLines == 0 && result.output.contains("PASS") { clean += 1 }
            }
            if wrong > 0 { return true }
            if clean == runs { return false }
            Issue.record("only \(clean) of \(runs) runs completed cleanly, and none showed the bug")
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
            "CopyToBorrowOptimization: a -O client frees a class field of a -O -wmo library's ~Copyable struct while still using it",
            { #expect(fired == false) },
            when: {
                #if compiler(<6.5)
                    true
                #else
                    false
                #endif
            }
        )
    }
}

// swiftlint:enable no_try_optional

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    /// `/usr/bin/env` does not exist on Windows. There, a process set up to run a tool
    /// through it runs the tool found on Path instead; elsewhere nothing changes.
    func resolveEnv(_ process: Process) {
        #if os(Windows)
            guard process.executableURL?.path.hasSuffix("/usr/bin/env") == true,
                let arguments = process.arguments, let name = arguments.first
            else { return }
            if FileManager.default.fileExists(atPath: name) {
                process.executableURL = URL(fileURLWithPath: name)
                process.arguments = Array(arguments.dropFirst())
                return
            }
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
