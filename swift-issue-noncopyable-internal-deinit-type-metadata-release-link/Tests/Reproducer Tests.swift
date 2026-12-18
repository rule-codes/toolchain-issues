import Testing

#if canImport(Darwin)
    import Foundation
#endif

// A public ~Copyable struct holds an internal ~Copyable struct with a deinit. A client
// in another module that destroys the public value does not link in a release build on
// macOS: "type metadata for Lib.Half" is undefined. A debug build links, and so does a
// release build on Linux. The record saw it with `swift build -c release`, so the test
// stages the package and builds it OUT OF PROCESS.

// swiftlint:disable no_try_optional

@Suite
struct NoncopyableInternalDeinitTypeMetadataReleaseLinkReproducer {

    #if canImport(Darwin)
        static func run(_ arguments: [String], in directory: URL) -> (status: Int32, output: String)? {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = arguments
            process.currentDirectoryURL = directory
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do { try process.run() } catch { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        }
    #endif

    /// `true` when the release build fails to link on the missing metadata, `false` when
    /// it links, `nil` when inconclusive.
    static func bugFires() -> Bool? {
        #if canImport(Darwin)
            let reproducer = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Sources/Reproducer")
            let pid = ProcessInfo.processInfo.processIdentifier
            let work = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("noncopyable-deinit-release-link-\(pid)")
            try? FileManager.default.removeItem(at: work)
            defer { try? FileManager.default.removeItem(at: work) }
            let files = [
                ("Package.swift.txt", "Package.swift"),
                ("Lib.swift.txt", "Sources/Lib/Lib.swift"),
                ("main.swift.txt", "Sources/App/main.swift"),
            ]
            for (source, target) in files {
                let destination = work.appendingPathComponent(target)
                guard
                    (try? FileManager.default.createDirectory(
                        at: destination.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )) != nil,
                    (try? FileManager.default.copyItem(at: reproducer.appendingPathComponent(source), to: destination)) != nil
                else { return nil }
            }
            guard let result = run(["swift", "build", "-c", "release"], in: work) else { return nil }
            if result.status == 0 { return false }
            if result.output.contains("type metadata for Lib.Half") { return true }
            Issue.record("the release build failed for another reason (exit \(result.status)):\n\(result.output.suffix(3000))")
            return nil
        #else
            return nil
        #endif
    }

    @Test
    func reproducer() {
        #if canImport(Darwin)
            guard let fired = Self.bugFires() else {
                Issue.record("no verdict: the reproduction could not be staged or built here (a reason recorded above, if any, says why)")
                return
            }
            withKnownIssue(
                "a release build on macOS misses the type metadata of an internal ~Copyable field with a deinit",
                { #expect(fired == false) },
                when: {
                    #if compiler(<6.5)
                        true
                    #else
                        false
                    #endif
                }
            )
        #endif
    }
}

// swiftlint:enable no_try_optional
