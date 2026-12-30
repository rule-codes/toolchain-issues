import Foundation
import Synchronization

/// One command run to completion or timeout, with stdout and stderr combined.
public struct Invocation: Sendable {
    public var arguments: [String]
    public var directory: URL
    public var environment: [String: String]?
    public var timeout: TimeInterval

    public init(arguments: [String], directory: URL, environment: [String: String]? = nil, timeout: TimeInterval = 120) {
        self.arguments = arguments
        self.directory = directory
        self.environment = environment
        self.timeout = timeout
    }

    public struct Result: Sendable {
        public var status: Int32
        /// The signal that ended the command, if one did.
        public var signal: Int32?
        public var output: String
        public var timedOut: Bool
    }

    /// A command that was found but could not be started.
    public struct LaunchFailure: Error, CustomStringConvertible {
        public var executable: String
        public var directory: String
        public var underlying: String
        public var description: String { "cannot start \(executable) in \(directory): \(underlying)" }
    }

    /// Runs the first argument, looked up on `PATH` unless it is a path. A
    /// command that is not found exits 127, as from a shell.
    public func run() throws -> Result {
        let name = arguments.first ?? ""
        guard let executable = Invocation.executable(name, in: directory, environment: environment ?? ProcessInfo.processInfo.environment) else {
            return Result(status: 127, output: "\(name): command not found on PATH\n", timedOut: false)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = Array(arguments.dropFirst())
        process.currentDirectoryURL = directory
        if let environment { process.environment = environment }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice

        let collected = Collected()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if !data.isEmpty { collected.append(data) }
        }
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            throw LaunchFailure(executable: executable.path, directory: directory.path, underlying: "\(error)")
        }

        var timedOut = false
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            process.waitUntilExit()
        }
        process.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        collected.append(pipe.fileHandleForReading.readDataToEndOfFile())
        let signal = process.terminationReason == .uncaughtSignal ? process.terminationStatus : nil
        return Result(status: process.terminationStatus, signal: signal, output: collected.string, timedOut: timedOut)
    }
}

extension Invocation {
    /// `name` as an executable file: itself when it is a path, read from
    /// `directory`, else the first match on `PATH`. On Windows, `PATH` is `Path` and `;`-separated, and a
    /// name without an extension also matches with each of `PATHEXT`'s.
    static func executable(_ name: String, in directory: URL, environment: [String: String]) -> URL? {
        #if os(Windows)
        let separator: Character = ";"
        let isPath = name.contains("/") || name.contains("\\")
        func variable(_ key: String) -> String? {
            environment.first { $0.key.uppercased() == key }?.value
        }
        let extensions = URL(fileURLWithPath: name).pathExtension.isEmpty
            ? (variable("PATHEXT") ?? ".EXE;.CMD;.BAT").split(separator: ";").map(String.init)
            : [""]
        #else
        let separator: Character = ":"
        let isPath = name.contains("/")
        func variable(_ key: String) -> String? { environment[key] }
        let extensions = [""]
        #endif
        if isPath { return URL(fileURLWithPath: name, relativeTo: directory).absoluteURL }
        for folder in (variable("PATH") ?? "").split(separator: separator) {
            for suffix in extensions {
                let candidate = URL(fileURLWithPath: String(folder)).appendingPathComponent(name + suffix)
                // On Windows, isExecutableFile is true for some missing files
                // (gh.COM next to gh.exe, on GitHub's runner), so also ask
                // that the file exist.
                var isDirectory: ObjCBool = false
                if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory), !isDirectory.boolValue,
                   FileManager.default.isExecutableFile(atPath: candidate.path) {
                    return candidate
                }
            }
        }
        return nil
    }
}

final class Collected: Sendable {
    // swift-linter:disable:next lock without reason
    // REASON: the pipe's readabilityHandler appends from its own queue while the synchronous run() reads; no await.
    private let data = Mutex(Data())

    func append(_ chunk: Data) {
        data.withLock { $0.append(chunk) }
    }

    var string: String {
        data.withLock { String(decoding: $0, as: UTF8.self) }
    }
}
