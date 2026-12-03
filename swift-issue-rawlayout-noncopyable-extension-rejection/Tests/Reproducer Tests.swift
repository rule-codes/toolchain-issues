import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// REJECTS-VALID: `S<T: ~Copyable>.R` refers to `T` in its body. Module B adds
// `extension S.R: P {}`, where `P` (module A) has `associatedtype T`. That
// extension carries the default `T: Copyable` requirement, and its inferred
// type witness `R.T` captures the name `T` in R's body, so the body is
// rejected with "type 'T' does not conform to protocol 'Copyable'" (the same
// name capture as swiftlang/swift#89684). Module B fails compilation by
// design, so the sources are NOT live SwiftPM targets; the probe drives them
// out of process, and `withKnownIssue` flips RED the moment module B
// typechecks cleanly.

@Suite
struct RawlayoutNoncopyableExtensionRejectionReproducer {

    /// Builds module A (always compiles — positive control), then typechecks
    /// module B against it with the RawLayout feature. Returns `true` if the
    /// Copyable rejection fired, `false` if module B typechecked cleanly,
    /// `nil` if inconclusive.
    static func bugFires() -> Bool? {
        #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
            let sourcesRoot = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()  // Tests/
                .deletingLastPathComponent()  // issue root
                .appendingPathComponent("Sources")
            let namespaceDir = sourcesRoot.appendingPathComponent("ReproducerStorageNamespace")
            let inlineDir = sourcesRoot.appendingPathComponent("ReproducerStorageInline")

            func swiftFiles(in directory: URL) -> [String] {
                ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
                    .filter { $0.hasSuffix(".swift") }
                    .sorted()
                    .map { directory.appendingPathComponent($0).path }
            }
            let namespaceSources = swiftFiles(in: namespaceDir)
            let inlineSources = swiftFiles(in: inlineDir)
            guard !namespaceSources.isEmpty, !inlineSources.isEmpty else { return nil }

            let work = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent(
                    "rawlayout-rejection-test-\(ProcessInfo.processInfo.processIdentifier)"
                )
            try? FileManager.default.removeItem(at: work)
            guard
                (try? FileManager.default.createDirectory(
                    at: work,
                    withIntermediateDirectories: true
                )) != nil
            else { return nil }
            defer { try? FileManager.default.removeItem(at: work) }

            func run(_ arguments: [String]) -> (status: Int32, stderr: String)? {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                process.arguments = ["swiftc"] + arguments
                process.currentDirectoryURL = work
                let errors = Pipe()
                process.standardError = errors
                process.standardOutput = Pipe()
                resolveEnv(process)
                do { try process.run() } catch { return nil }
                let text =
                    String(
                        data: errors.fileHandleForReading.readDataToEndOfFile(),
                        encoding: .utf8
                    ) ?? ""
                process.waitUntilExit()
                return (process.terminationStatus, text)
            }

            guard
                let moduleA = run(
                    [
                        "-wmo", "-parse-as-library", "-emit-module",
                        "-emit-module-path", "StorageNamespaceLib.swiftmodule",
                        "-module-name", "StorageNamespaceLib",
                    ] + namespaceSources
                ), moduleA.status == 0
            else { return nil }

            guard
                let moduleB = run(
                    [
                        "-wmo", "-parse-as-library", "-typecheck",
                        "-enable-experimental-feature", "RawLayout", "-I", ".",
                    ] + inlineSources
                )
            else { return nil }

            if moduleB.stderr.contains("does not conform to protocol 'Copyable'") { return true }
            if moduleB.status == 0 { return false }
            return nil
        #else
            return nil
        #endif
    }

    @Test
    func reproducer() {
        guard let fired = Self.bugFires() else { Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)"); return }
        withKnownIssue(
            "conformance of a type nested in S<T: ~Copyable> captures T: 'T' does not conform to protocol 'Copyable' (swiftlang/swift#89684)",
            { #expect(fired == false) },
            when: { true }
        )
    }
}

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    /// `/usr/bin/env` does not exist on Windows. There, a process set up to run a tool
    /// through it runs the tool found on Path instead; elsewhere nothing changes.
    func resolveEnv(_ process: Process) {
        #if os(Windows)
            guard process.executableURL?.path.hasSuffix("/usr/bin/env") == true,
                let arguments = process.arguments, let name = arguments.first
            else { return }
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
