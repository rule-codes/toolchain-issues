import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

// rule-codes/toolchain-issues#115. Under -strict-memory-safety, the warning "expression
// uses unsafe constructs" on a property wrapper attribute over an unsafe pointer has the
// fix-it `unsafe ` after the `@`. `@unsafe W var p` does not parse. The test reads the
// fix-it from the compiler's llvm-style output, applies it, and parses the result.

@Suite
struct StrictMemorySafetyPropertyWrapperUnsafeFixitReproducer {

    static func swiftc(_ arguments: [String]) -> (status: Int32, output: String)? {
        #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["swiftc"] + arguments
            let pipe = Pipe()
            process.standardError = pipe
            process.standardOutput = pipe
            resolveEnv(process)
            do { try process.run() } catch {
                Issue.record("could not launch swiftc: \(error)")
                return nil
            }
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return (process.terminationStatus, output)
        #else
            return nil
        #endif
    }

    /// `true` when the fix-it gives code that does not parse, `false` when it parses or no
    /// fix-it is offered, `nil` when inconclusive.
    static func bugFires() -> Bool? {
        #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
            let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("Fixit.swift.txt")
            guard let text = try? String(contentsOf: source, encoding: .utf8) else {
                Issue.record("could not read Fixit.swift.txt")
                return nil
            }
            let pid = ProcessInfo.processInfo.processIdentifier
            let temporary = URL(fileURLWithPath: NSTemporaryDirectory())
            let original = temporary.appendingPathComponent("unsafe-fixit-\(pid).swift")
            let fixed = temporary.appendingPathComponent("unsafe-fixit-fixed-\(pid).swift")
            defer {
                try? FileManager.default.removeItem(at: original)
                try? FileManager.default.removeItem(at: fixed)
            }
            do { try text.write(to: original, atomically: true, encoding: .utf8) } catch {
                Issue.record("could not stage the source: \(error)")
                return nil
            }
            guard let check = swiftc(["-typecheck", "-strict-memory-safety", "-diagnostic-style", "llvm", original.path])
            else { return nil }

            // A diagnostic in llvm style is three lines: the message, the source line and the
            // caret, then one line per fix-it with its text at the fix-it's column.
            let lines = check.output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let diagnostic = /:3:(\d+): warning: expression uses unsafe constructs/
            guard
                let index = lines.firstIndex(where: { $0.contains(diagnostic) }),
                let match = lines[index].firstMatch(of: diagnostic),
                let column = Int(match.1)
            else { return false }
            guard index + 3 < lines.count, lines[index + 3].count >= column,
                !lines[index + 3].contains(": ")
            else { return false }
            let insertion = String(lines[index + 3].dropFirst(column - 1))
            var sourceLines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let line = sourceLines[2]
            let cut = line.index(line.startIndex, offsetBy: column - 1)
            sourceLines[2] = String(line[..<cut]) + insertion + String(line[cut...])
            do { try sourceLines.joined(separator: "\n").write(to: fixed, atomically: true, encoding: .utf8) } catch {
                Issue.record("could not write the fixed source: \(error)")
                return nil
            }
            guard let parse = swiftc(["-parse", fixed.path]) else { return nil }
            return parse.status != 0
        #else
            return nil
        #endif
    }

    @Test
    func reproducer() {
        guard let fired = Self.bugFires() else {
            Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
            return
        }
        withKnownIssue("rule-codes/toolchain-issues#115 — the unsafe fix-it on a property wrapper attribute does not parse") {
            #expect(fired == false)
        }
    }
}

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    /// `/usr/bin/env` does not exist on Windows. There, the tool is found on Path instead.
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
