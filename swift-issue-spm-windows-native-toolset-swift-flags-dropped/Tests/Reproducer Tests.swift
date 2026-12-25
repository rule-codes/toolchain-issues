import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct Reproducer {

    static var onWindows: Bool {
        #if os(Windows)
            return true
        #else
            return false
        #endif
    }

    static let message = "the flag did not reach the destination target"

    #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
        static func swift(_ arguments: [String], in directory: URL) -> (status: Int32, output: String)? {
            #if os(Windows)
                let name = "swift.exe"
                let separator: Character = ";"
            #else
                let name = "swift"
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
                process.arguments = found == nil ? ["swift"] + arguments : arguments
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

        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("toolset-dropped-\(ProcessInfo.processInfo.processIdentifier)")
            defer { try? FileManager.default.removeItem(at: work) }
            let files: [String: String] = [
                "Package.swift": """
                // swift-tools-version: 6.0
                import PackageDescription

                let package = Package(name: "P", targets: [.target(name: "L")])
                """,
                "Sources/L/L.swift": """
                #if !DESTINATION_ONLY
                #error("the flag did not reach the destination target")
                #endif
                public let l = 0
                """,
                "toolset.json": """
                { "schemaVersion": "1.0", "swiftCompiler": { "extraCLIOptions": ["-DDESTINATION_ONLY"] } }
                """,
            ]
            do {
                for (path, text) in files {
                    let url = work.appendingPathComponent(path)
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try text.write(to: url, atomically: true, encoding: .utf8)
                }
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            guard let result = swift(["build", "--build-system", "native", "--toolset", "toolset.json"], in: work) else {
                Issue.record("no swift to run")
                return nil
            }
            if result.status == 0 { return false }
            if result.output.contains(message) { return true }
            Issue.record("the build failed without the record's message (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
        }
    #else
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
            "https://github.com/rule-codes/toolchain-issues/issues/154",
            { #expect(!fired) },
            when: { Self.onWindows }
        )
    }
}
