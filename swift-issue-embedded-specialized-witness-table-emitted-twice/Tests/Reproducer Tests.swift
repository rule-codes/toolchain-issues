import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        enum Verdict {
            case tested(fired: Bool)
            case notApplicable(String)
        }

        static func verdict() -> Verdict? {
            let source = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Reproducer/Repro.swift.txt")
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-70-\(ProcessInfo.processInfo.processIdentifier)")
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
            guard let launcher = tool("swiftc") else {
                Issue.record("no swiftc to run")
                return nil
            }
            #if os(macOS)
                let target = "arm64-apple-none-macho"
            #elseif os(Windows)
                let target = "x86_64-unknown-windows-msvc"
            #else
                let target = "x86_64-unknown-none-elf"
            #endif
            func compile(_ file: String) -> (status: Int32, output: String, timedOut: Bool) {
                run(launcher, ["-target", target, "-enable-experimental-feature", "Embedded", "-wmo", "-O", "-parse-as-library", "-emit-sil", file], in: work, seconds: 600)
            }
            let control = compile("control.swift")
            if control.status != 0 {
                return .notApplicable("this toolchain cannot compile Embedded Swift for \(target):\n\(control.output.suffix(1000))")
            }
            let result = compile("repro.swift")
            if result.timedOut {
                Issue.record("swiftc ran past its time limit")
                return nil
            }
            if result.status == 0 {
                let tables = result.output.split(separator: "\n")
                    .filter { $0.hasPrefix("sil_witness_table") && $0.contains("[specialized] Box<Wrapper<S, A>>") }
                    .count
                if tables == 2 { return .tested(fired: true) }
                if tables == 1 { return .tested(fired: false) }
                Issue.record("expected one or two specialized witness tables, found \(tables)")
                return nil
            }
            Issue.record("swiftc failed without the record's markers (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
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

        @Test
        func reproducer() {
            switch Self.verdict() {
            case nil:
                Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")

            case .notApplicable(let reason):
                #if os(Linux)
                    Issue.record("no verdict: the Linux toolchain should compile Embedded Swift, and its control did not: \(reason)")
                #else
                    print("not applicable: \(reason)")
                #endif

            case .tested(let fired):
                withKnownIssue(
                    "rule-codes/toolchain-issues#70",
                    { #expect(fired == false) },
                    when: { isBeforeFix() }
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

func isBeforeFix() -> Bool {
    #if compiler(>=6.5)
        return false
    #else
        return true
    #endif
}
