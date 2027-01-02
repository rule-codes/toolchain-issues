import Foundation
import Testing
@testable import Toolchain_Report

@Suite struct `Command Tests` {
    static func run(_ source: String) throws -> String {
        let words = ["swiftc", "{}", "-o", "repro", "&&", "./repro"]
        let empty = Signature(crashed: false, assertion: nil, phase: nil, frames: [])
        return try Reduction(command: words, fileName: "repro.swift", signature: empty).invoke(source: source, command: words).output
    }

    static func problem(_ line: String) -> String? {
        Command(line.split(separator: " ").map(String.init)).problem
    }

    @Test func `only the program that the build made may follow it`() {
        #expect(Self.problem("swiftc -c repro.swift") == nil)
        #expect(Self.problem("swiftc -O repro.swift -o repro && ./repro") == nil)
        #expect(Self.problem("swiftc repro.swift -o repro && ./other") != nil)
        #expect(Self.problem("swiftc repro.swift && ./repro") != nil)
        #expect(Self.problem("swiftc repro.swift -o repro &&") != nil)
        #expect(Self.problem("swiftc repro.swift -o repro && ./repro && ./repro") != nil)
        #expect(Self.problem("swiftc repro.swift | grep error") != nil)
    }

    @Test func `the toolchain is given to the build, not to the program`() {
        let words = ["xcrun", "swiftc", "{}", "-o", "repro", "&&", "./repro"]
        #expect(Matrix.arguments(words, on: "6.4.1") == ["swiftly", "run", "swiftc", "{}", "-o", "repro", "+6.4.1", "&&", "./repro"])
        #expect(Matrix.arguments(words, on: "windows-6.4.1") == ["swiftc", "{}", "-o", "repro", "&&", "./repro"])
        #expect(Matrix.arguments(words, on: "xcode-27.2") == words)
    }

    @Test func `a record may run the program it builds`() throws {
        let command = "swiftc repro.swift -o repro && ./repro"
        let body = try `Readiness Tests`.fixture("windows.md").replacingOccurrences(of: "swiftc -parse-as-library -c repro.swift", with: command)
        #expect(Readiness.ready.findings(Report(body: body), on: `Windows Tests`.date).map(\.description) == [])
        let piped = body.replacingOccurrences(of: command, with: "swiftc repro.swift | tail")
        #expect(Readiness.ready.findings(Report(body: piped), on: `Windows Tests`.date).contains { $0.field == .reproduction })
    }

    #if !os(Windows)
    @Test func `a program that a signal ends has a signature, and one that ends well has none`() throws {
        let killed = try Self.run("import Foundation\nraise(SIGSEGV)\n")
        let signature = Signature(output: killed)
        #expect(signature == Signature(crashed: true, assertion: nil, phase: "Program ended by signal 11", frames: []))
        #expect(signature.matches(killed))
        #expect(signature.sharesDefect(with: signature))
        #expect(Report(body: "### Crash signature\n\n```text\n\(signature)\n```\n").signature == signature)

        let other = try Self.run("import Foundation\nraise(SIGABRT)\n")
        #expect(!signature.matches(other))

        let fine = try Self.run("print(\"fine\")\n")
        #expect(fine.contains("fine"))
        #expect(!Signature(output: fine).crashed)
    }

    @Test func `a build that fails runs no program`() throws {
        let output = try Self.run("let x: Int = \"\"\n")
        #expect(output.contains("error:"))
        #expect(!output.contains("command not found") && !output.contains(Signature.programEnd))
    }
    #endif
}
