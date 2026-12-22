import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    enum Verdict {
        case compilerRunsOn
        case compilerEnds
    }

    static let limit: Double = 30

    static let modules: [String] = ["m", "module", "n", "repro", "reproducer", "a_module", "a_module_with_a_long_name", "z"]

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func verdict() -> Verdict? {
            let source = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Reproducer/Reproducer.swift.txt")
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-118-\(ProcessInfo.processInfo.processIdentifier)")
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
            let check = run(swiftc, ["-typecheck", "-parse-as-library", "repro.swift"], in: work, seconds: limit)
            if check.timedOut || check.status != 0 {
                Issue.record("could not type-check the reproduction (exit \(check.status)):\n\(check.output.suffix(3000))")
                return nil
            }
            for module in modules {
                let result = run(
                    swiftc,
                    ["-Onone", "-c", "-parse-as-library", "-module-name", module, "repro.swift", "-o", "repro.o"],
                    in: work,
                    seconds: limit
                )
                if result.timedOut { return .compilerRunsOn }
                if result.status != 0 {
                    Issue.record("swiftc failed (exit \(result.status)):\n\(result.output.suffix(3000))")
                    return nil
                }
            }
            return .compilerEnds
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
        ) -> (status: Int32, output: String, timedOut: Bool) {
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
            if timedOut {
                #if os(Windows)
                    let end = Process()
                    end.executableURL = URL(fileURLWithPath: "C:\\Windows\\System32\\taskkill.exe")
                    end.arguments = ["/F", "/T", "/PID", "\(process.processIdentifier)"]
                    if (try? end.run()) != nil { end.waitUntilExit() }
                #else
                    kill(process.processIdentifier, SIGKILL)
                #endif
            }
            process.waitUntilExit()
            try? handle.close()
            let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            return (process.terminationStatus, output, timedOut)
        }
    #else
        static func verdict() -> Verdict? {
            Issue.record("this platform can't launch a tool from a test")
            return nil
        }
    #endif

    @Test
    func reproducer() {
        guard let verdict = Self.verdict() else {
            Issue.record(
                "no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)"
            )
            return
        }
        #if compiler(>=6.5)
            #expect(verdict == .compilerEnds)
        #else
            withKnownIssue("rule-codes/toolchain-issues#118") { #expect(verdict == .compilerEnds) }
        #endif
    }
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
