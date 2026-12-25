import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    import Foundation
#endif

@Suite
struct RuntimeDemangleDeepGenericTypeStackOverflowReproducer {

    #if os(Windows)
        static let depth = 200
        static let stack = 256
    #else
        static let depth = 500
        static let stack = 512
    #endif

    static var program: String {
        let type = String(repeating: "N<", count: depth) + "Int" + String(repeating: ">", count: depth)
        return """
            import Foundation
            struct N<T> {}
            func make() -> Any.Type { [\(type)].self }
            let done = DispatchSemaphore(value: 0)
            let thread = Thread { _ = ObjectIdentifier(make()); print("resolved"); done.signal() }
            thread.stackSize = \(stack) * 1024
            thread.start()
            done.wait()

            """
    }

    static func bugFires() -> Bool? {
        #if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
            let pid = ProcessInfo.processInfo.processIdentifier
            let temporary = URL(fileURLWithPath: NSTemporaryDirectory())
            let source = temporary.appendingPathComponent("deep-generic-demangle-\(pid).swift")
            let binary = temporary.appendingPathComponent(programName("deep-generic-demangle-\(pid)"))
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: binary)
            }
            do { try program.write(to: source, atomically: true, encoding: .utf8) } catch {
                Issue.record("could not write the program: \(error)")
                return nil
            }

            let compile = Process()
            compile.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            compile.arguments = ["swiftc", "-Onone", "-module-name", "main", source.path, "-o", binary.path]
            let compileErrors = Pipe()
            compile.standardError = compileErrors
            compile.standardOutput = Pipe()
            resolveEnv(compile)
            do { try compile.run() } catch {
                Issue.record("could not launch swiftc: \(error)")
                return nil
            }
            let compileText = String(decoding: compileErrors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            compile.waitUntilExit()
            guard compile.terminationStatus == 0 else {
                Issue.record("swiftc failed:\n\(compileText.suffix(3000))")
                return nil
            }

            let run = Process()
            run.executableURL = binary
            var environment = ProcessInfo.processInfo.environment
            environment["SWIFT_BACKTRACE"] = "enable=no"
            run.environment = withToolchainRuntime(environment)
            let output = Pipe()
            run.standardOutput = output
            run.standardError = FileHandle.nullDevice
            do { try run.run() } catch {
                Issue.record("could not launch the program: \(error)")
                return nil
            }
            let outputText = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            run.waitUntilExit()

            if run.terminationReason == .uncaughtSignal { return true }
            #if os(Windows)
                if run.terminationStatus == Int32(bitPattern: 0xC000_00FD) { return true }
            #endif
            if run.terminationStatus == 0 && outputText.contains("resolved") { return false }
            Issue.record("the program ended without a verdict (exit \(run.terminationStatus)):\n\(outputText.suffix(3000))")
            return nil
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
        withKnownIssue("rule-codes/toolchain-issues#107 — runtime: demangling a type nested 500 deep overflows a 512 KiB stack") {
            #expect(fired == false)
        }
    }
}

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin) || os(Windows)
    func withToolchainRuntime(_ environment: [String: String]) -> [String: String] {
        #if os(macOS)
            for directory in (environment["PATH"] ?? "").split(separator: ":") {
                let swiftc = URL(fileURLWithPath: String(directory)).appendingPathComponent("swiftc")
                guard FileManager.default.isExecutableFile(atPath: swiftc.path) else { continue }
                let resolved = swiftc.resolvingSymlinksInPath()
                guard !resolved.path.contains(".app/Contents/Developer") else { return environment }
                let runtime = resolved.deletingLastPathComponent().deletingLastPathComponent()
                    .appendingPathComponent("lib/swift/macosx")
                guard FileManager.default.fileExists(atPath: runtime.appendingPathComponent("libswiftCore.dylib").path)
                else { return environment }
                var environment = environment
                environment["DYLD_LIBRARY_PATH"] = runtime.path
                return environment
            }
        #endif
        return environment
    }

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

    func programName(_ base: String) -> String {
        #if os(Windows)
            return "\(base).exe"
        #else
            return base
        #endif
    }
#endif
