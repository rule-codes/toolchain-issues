import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    enum Verdict {
        case compilerAborts
        case writtenNameDiffers
        case writtenNameAgrees
    }

    static let markers: [String] = ["Remangling failed"]

    static let name: String = "4Main3BoxVyAA4WrapVy"

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func verdict() -> Verdict? {
            let sources = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-103-\(ProcessInfo.processInfo.processIdentifier)")
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                try FileManager.default.copyItem(
                    at: sources.appendingPathComponent("Sources/Reproducer/A.swift.txt"),
                    to: work.appendingPathComponent("A.swift")
                )
                try FileManager.default.copyItem(
                    at: sources.appendingPathComponent("Sources/Reproducer/Main.swift.txt"),
                    to: work.appendingPathComponent("main.swift")
                )
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let swiftc = tool("swiftc") else {
                Issue.record("no swiftc to run")
                return nil
            }
            let module = run(
                swiftc,
                [
                    "-emit-module", "-module-name", "A", "A.swift", "-emit-module-path", "A.swiftmodule",
                    "-parse-as-library",
                ],
                in: work,
                seconds: 600
            )
            if module.timedOut || module.status != 0 {
                Issue.record("could not build module A (exit \(module.status)):\n\(module.output.suffix(3000))")
                return nil
            }
            let result = run(
                swiftc,
                ["-g", "-c", "main.swift", "-I", ".", "-parse-as-library", "-module-name", "Main", "-o", "main.o"],
                in: work,
                seconds: 600
            )
            if result.timedOut {
                Issue.record("swiftc ran past its time limit")
                return nil
            }
            if markers.contains(where: result.output.contains) { return .compilerAborts }
            if result.status != 0 {
                Issue.record("swiftc failed without the record's markers (exit \(result.status)):\n\(result.output.suffix(3000))")
                return nil
            }
            return writtenName(in: work)
        }

        static func writtenName(in work: URL) -> Verdict? {
            let object: Data
            do {
                object = try Data(contentsOf: work.appendingPathComponent("main.o"))
            } catch {
                Issue.record("could not read the object file: \(error)")
                return nil
            }
            let names = Set(
                object.split(separator: 0)
                    .map { String(decoding: $0, as: UTF8.self) }
                    .filter { $0.hasPrefix("$s") && $0.hasSuffix("D") && $0.contains(name) }
            )
            if names.isEmpty {
                Issue.record("the object file holds no debug-info name for Box<Wrap<E.S>>")
                return nil
            }
            guard let demangle = tool("swift-demangle") else {
                Issue.record("no swift-demangle to run")
                return nil
            }
            var differs = false
            for written in names.sorted() {
                let remangled = run(demangle, ["--remangle-new", written], in: work, seconds: 60)
                let text = remangled.output.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !remangled.timedOut, remangled.status == 0, text.hasPrefix("$s") else {
                    Issue.record("swift-demangle could not remangle \(written):\n\(remangled.output.suffix(3000))")
                    return nil
                }
                if text != written { differs = true }
            }
            return differs ? .writtenNameDiffers : .writtenNameAgrees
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
            if timedOut { process.terminate() }
            process.waitUntilExit()
            // swiftlint:disable:next no_try_optional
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
        withKnownIssue("rule-codes/toolchain-issues#103") { #expect(verdict == .writtenNameAgrees) }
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
