// Stages a package whose extension macro, from module Marker, adds a public conformance
// to protocol P of a second module, Lib, and builds the client with `public import Lib`
// and with `import Lib`. Exit 1 when neither builds: `public import` is reported unused
// and `import` is rejected for the public conformance (bug fired); 0 when one builds.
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
        .appendingPathComponent(
            "macro-conformance-protocol-import-\(ProcessInfo.processInfo.processIdentifier)"
        )

    // REASON: Process.run() throws an untyped Foundation error in this out-of-process harness.
    // swiftlint:disable:next typed_throws_required
    func run(_ arguments: [String], in directory: URL) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        resolveEnv(process)
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    // REASON: Foundation file-system and String I/O APIs throw untyped errors.
    func copy(
        _ name: String,
        to path: String,
        replacing replacements: [String: String] = [:]
    )
        // swiftlint:disable:next typed_throws_required
        throws
    {
        let destination = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try replacements.reduce(
            String(contentsOf: fixture.appendingPathComponent(name), encoding: .utf8)
        ) {
            $0.replacingOccurrences(of: $1.key, with: $1.value)
        }
        .write(to: destination, atomically: true, encoding: .utf8)
    }

    // REASON: This helper forwards the untyped Foundation errors from copy(_:to:replacing:).
    // swiftlint:disable:next typed_throws_required
    func build(import keyword: String) throws -> (status: Int32, output: String) {
        try copy(
            "Client.swift.txt",
            to: "Sources/Client/Client.swift",
            replacing: ["@IMPORT@": keyword]
        )
        return try run(["swift", "build", "--target", "Client"], in: root)
    }

    // REASON: FileManager.removeItem(at:) throws an untyped error during best-effort cleanup.
    // swiftlint:disable:next no_try_optional
    defer { try? FileManager.default.removeItem(at: root) }

    do {
        try copy("Package.swift.txt", to: "Package.swift")
        try copy("Lib.swift.txt", to: "Sources/Lib/Lib.swift")
        try copy("Marker.swift.txt", to: "Sources/Marker/Marker.swift")
        try copy("MarkedMacro.swift.txt", to: "Sources/MarkerMacros/MarkedMacro.swift")
        let internalImport = try build(import: "import")
        let rejected = internalImport.status != 0
            && internalImport.output.contains("'Lib' was not imported publicly")
        let publicImport = try build(import: "public import")
        let unused = publicImport.status != 0
            && publicImport.output.contains("public import of 'Lib' was not used")
        if rejected && unused {
            print("bug fired: `import Lib` is rejected for the public conformance, and `public import Lib` is reported unused")
            exit(1)
        }
        if internalImport.status == 0 || publicImport.status == 0 {
            print("built (bug did not fire)")
            exit(0)
        }
        let output = "\(internalImport.output)\n\(publicImport.output)"
        let errors = output.split(separator: "\n").filter { $0.contains("error:") }
            .map { String($0.prefix(300)) }.joined(separator: "\n")
        FileHandle.standardError.write(
            Data("unexpected build failure:\n\(output)\nerror lines:\n\(errors.suffix(2500))\n".utf8)
        )
        exit(2)
    } catch {
        FileHandle.standardError.write(Data("could not stage reproducer: \(error)\n".utf8))
        exit(2)
    }

#endif
