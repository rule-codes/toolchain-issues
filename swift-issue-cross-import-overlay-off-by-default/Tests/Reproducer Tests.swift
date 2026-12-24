import Testing

#if os(Linux)
    import Foundation

    @Suite
    struct CrossImportOverlayOffByDefaultReproducer {
        static func typecheck(_ arguments: [String]) throws -> (status: Int32, output: String) {
            let source = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Sources/reproducer.swift")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["swiftc", "-typecheck", "-parse-as-library", source.path] + arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }

        static func bugFires() throws -> Bool? {
            let plain = try typecheck([])
            if plain.status == 0 { return false }
            let enabled = try typecheck(["-Xfrontend", "-enable-cross-import-overlays"])
            if enabled.status == 0 && plain.output.contains("conform to 'Attachable'") { return true }
            Issue.record("no verdict:\n\(plain.output.suffix(2000))\n\(enabled.output.suffix(2000))")
            return nil
        }

        @Test
        func `A file importing Testing and Foundation can record Data`() throws {
            guard let fired = try Self.bugFires() else { return }
            withKnownIssue("https://github.com/rule-codes/toolchain-issues/issues/126") {
                #expect(!fired)
            }
        }
    }
#endif
