// Builds module Lib, whose `@inlinable` method returns `Wrap<some View>` with an
// underlying type that names the receiver's type twice, then compiles a client
// that chains the method sixteen times, at -O.
// Exit 1 when swift-frontend aborts with "Possible non-terminating type
// substitution detected" (bug fired), 0 when the client compiles, 2 otherwise.
#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)

    import Foundation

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

    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixture")
    let root = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("opaque-doubling-\(ProcessInfo.processInfo.processIdentifier)")

    // REASON: Process.run() throws an untyped Foundation error in this out-of-process harness.
    // swiftlint:disable:next typed_throws_required
    func run(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = arguments
        process.currentDirectoryURL = root
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        resolveEnv(process)
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    // REASON: FileManager.removeItem(at:) throws an untyped error during best-effort cleanup.
    // swiftlint:disable:next no_try_optional
    defer { try? FileManager.default.removeItem(at: root) }

    do {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for name in ["Lib", "Client"] {
            try String(contentsOf: fixture.appendingPathComponent("\(name).swift.txt"), encoding: .utf8)
                .write(to: root.appendingPathComponent("\(name).swift"), atomically: true, encoding: .utf8)
        }
        let library = try run([
            "swiftc", "-O", "-parse-as-library", "-module-name", "Lib", "-emit-module",
            "-emit-module-path", "Lib.swiftmodule", "Lib.swift",
        ])
        guard library.status == 0 else {
            FileHandle.standardError.write(Data("module Lib did not build:\n\(library.output)\n".utf8))
            exit(2)
        }
        let client = try run(["swiftc", "-O", "-parse-as-library", "-I", ".", "-c", "Client.swift", "-o", "Client.o"])
        if client.output.contains("non-terminating type substitution") {
            print("bug fired: swift-frontend aborts in substOpaqueTypesWithUnderlyingTypes")
            exit(1)
        }
        if client.status == 0 {
            print("compiled (bug did not fire)")
            exit(0)
        }
        FileHandle.standardError.write(Data("unexpected compile failure:\n\(client.output.suffix(3000))\n".utf8))
        exit(2)
    } catch {
        FileHandle.standardError.write(Data("could not stage reproducer: \(error)\n".utf8))
        exit(2)
    }

#endif
