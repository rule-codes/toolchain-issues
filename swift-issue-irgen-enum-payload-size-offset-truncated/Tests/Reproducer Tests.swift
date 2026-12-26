import Foundation
import Testing

@Suite
struct EnumPayloadSizeOffsetTruncatedReproducer {
    static func source(parameters count: Int) -> String {
        let generics = (0..<count).map { "T\($0): P" }.joined(separator: ", ")
        let arguments = Array(repeating: "A", count: count).joined(separator: ", ")
        return """
            protocol P {}
            struct A: P { var v: Int }
            enum E<\(generics)> {
              case a(T0)
              case b(T1)
            }
            let values: [E<\(arguments)>] = [.a(A(v: 1)), .b(A(v: 2))]
            for value in values {
              switch value {
              case .a(let payload): print("a", payload.v)
              case .b(let payload): print("b", payload.v)
              }
            }

            """
    }

    static func bugFires() throws -> Bool? {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("enum-payload-size-offset-\(ProcessInfo.processInfo.processIdentifier)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var results: [Int: (build: Int32, run: Int32, output: String)] = [:]
        for count in [126, 130] {
            let input = directory.appendingPathComponent("enum\(count).swift")
            let program = directory.appendingPathComponent("enum\(count).exe")
            try source(parameters: count).write(to: input, atomically: true, encoding: .utf8)
            let build = try launch(tool("swiftc"), [input.path, "-o", program.path])
            guard build.status == 0 else {
                results[count] = (build.status, -1, build.output)
                continue
            }
            let run = try launch(program, [])
            results[count] = (0, run.status, run.output.replacingOccurrences(of: "\r", with: ""))
        }
        let expected = "a 1\nb 2\n"
        guard let control = results[126], let subject = results[130],
            control.build == 0, control.run == 0, control.output == expected
        else {
            Issue.record("the control with 126 parameters failed:\n\(results[126]?.output.suffix(3000) ?? "")")
            return nil
        }
        if subject.build != 0 {
            guard subject.output.contains("payload size offset too far from address point") else {
                Issue.record("130 parameters didn't compile:\n\(subject.output.suffix(3000))")
                return nil
            }
            print("130 parameters: the compiler stops on the offset assertion")
            return true
        }
        print("130 parameters: exit \(subject.run), output \(subject.output.prefix(200))")
        return subject.run != 0 || subject.output != expected
    }

    static func tool(_ name: String) -> URL {
        let path = ProcessInfo.processInfo.environment.first { $0.key.uppercased() == "PATH" }?.value ?? ""
        #if os(Windows)
            let (separator, file): (Character, String) = (";", name + ".exe")
        #else
            let (separator, file): (Character, String) = (":", name)
        #endif
        return path.split(separator: separator)
            .map { URL(fileURLWithPath: String($0)).appendingPathComponent(file) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) } ?? URL(fileURLWithPath: file)
    }

    static func launch(_ executable: URL, _ arguments: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment
            .merging(["SWIFT_BACKTRACE": "enable=no"]) { _, new in new }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    @Test
    func `A multi-payload enum with 130 constrained generic parameters runs`() throws {
        guard let fired = try Self.bugFires() else {
            Issue.record("no verdict: the reproduction could not be built or run here (see above)")
            return
        }
        withKnownIssue("https://github.com/rule-codes/toolchain-issues/issues/164") {
            #expect(!fired)
        }
    }
}
