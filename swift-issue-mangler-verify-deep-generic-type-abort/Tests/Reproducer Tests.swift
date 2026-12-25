import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static var program: String {
            let depth = 300
            let type = String(repeating: "N<", count: depth) + "Int" + String(repeating: ">", count: depth)
            return """
                struct N<T> {}
                func make() -> Any.Type { [\(type)].self }

                """
        }

        static func swiftc(_ arguments: [String], in directory: URL) -> (status: Int32, output: String)? {
            #if os(Windows)
                let name = "swiftc.exe"
                let separator: Character = ";"
            #else
                let name = "swiftc"
                let separator: Character = ":"
            #endif
            let environment = ProcessInfo.processInfo.environment
            let found = (environment["PATH"] ?? environment["Path"] ?? "")
                .split(separator: separator)
                .map { URL(fileURLWithPath: String($0)).appendingPathComponent(name) }
                .first { FileManager.default.isExecutableFile(atPath: $0.path) }
            let process = Process()
            #if os(macOS)
                process.executableURL = found ?? URL(fileURLWithPath: "/usr/bin/xcrun")
                process.arguments = found == nil ? ["swiftc"] + arguments : arguments
            #else
                guard let found else { return nil }
                process.executableURL = found
                process.arguments = arguments
            #endif
            process.currentDirectoryURL = directory
            let output = Pipe()
            process.standardOutput = output
            process.standardError = output
            do { try process.run() } catch { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }

        static func hasAssertions() -> Bool {
            swiftc(["--version"], in: FileManager.default.temporaryDirectory)?.output.contains("+assertions") ?? false
        }

        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("mangler-verify-deep-\(ProcessInfo.processInfo.processIdentifier)")
            defer { try? FileManager.default.removeItem(at: work) }
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                try program.write(to: work.appendingPathComponent("t.swift"), atomically: true, encoding: .utf8)
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let result = swiftc(["-c", "-parse-as-library", "-module-name", "main", "t.swift"], in: work) else {
                Issue.record("no swiftc to run")
                return nil
            }
            if result.status == 0 { return false }
            if result.output.contains("Can't remangle") { return true }
            Issue.record("swiftc failed without the record's message (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
        }
    #else
        static func hasAssertions() -> Bool { false }

        static func bugFires() -> Bool? {
            Issue.record("this platform can't launch a tool from a test")
            return nil
        }
    #endif

    @Test
    func reproducer() {
        guard let fired = Self.bugFires() else {
            Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
            return
        }
        withKnownIssue(
            "https://github.com/rule-codes/toolchain-issues/issues/153",
            { #expect(!fired) },
            when: { Self.hasAssertions() }
        )
    }
}
