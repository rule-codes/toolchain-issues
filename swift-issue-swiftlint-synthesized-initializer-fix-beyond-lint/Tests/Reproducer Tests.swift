import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin)
    import Foundation
#endif

#if os(macOS)
    @Suite struct `SwiftLint Synthesized Initializer Fix Beyond Lint` {
        @Suite struct Unit {}
    }

    extension `SwiftLint Synthesized Initializer Fix Beyond Lint`.Unit {

        static func unmeasured<T>(sourceLocation: SourceLocation = #_sourceLocation) -> T? {
            Issue.record("no measurement: SwiftLint could not be had or a control failed here", sourceLocation: sourceLocation)
            return nil
        }

        static func measure() -> (reported: Int, corrected: Int)? {
            #if os(macOS)
                let sources = URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .appendingPathComponent("Sources/Reproducer")

                let work = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent(
                        "swiftlint-synth-init-test-\(ProcessInfo.processInfo.processIdentifier)"
                    )

                try? FileManager.default.removeItem(at: work)
                guard
                    (try? FileManager.default.createDirectory(
                        at: work.appendingPathComponent("Sources"),
                        withIntermediateDirectories: true
                    )) != nil
                else { return Self.unmeasured() }
                defer { try? FileManager.default.removeItem(at: work) }

                let staged = work.appendingPathComponent("Sources/Fixture.swift")
                guard
                    (try? FileManager.default.copyItem(
                        at: sources.appendingPathComponent("Fixture.swift.txt"),
                        to: staged
                    )) != nil,
                    (try? FileManager.default.copyItem(
                        at: sources.appendingPathComponent("Config.yml.txt"),
                        to: work.appendingPathComponent(".swiftlint.yml")
                    )) != nil
                else { return Self.unmeasured() }

                func run(_ arguments: [String]) -> (status: Int32, output: String)? {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
                    process.arguments = arguments
                    process.currentDirectoryURL = work
                    let pipe = Pipe()
                    process.standardOutput = pipe
                    process.standardError = pipe
                    do { try process.run() } catch { return nil }
                    let text =
                        String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
                        ?? ""
                    process.waitUntilExit()
                    return (process.terminationStatus, text)
                }

                func instrument() -> String? {
                    if let found = run(["which", "swiftlint"]), found.status == 0 { return "swiftlint" }
                    let archive = "https://github.com/realm/SwiftLint/releases/download/0.65.1/portable_swiftlint.zip"
                    let digest = "c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0"
                    let tool = work.appendingPathComponent("tool")
                    let zip = tool.appendingPathComponent("swiftlint.zip").path
                    guard
                        let fetched = run([
                            "curl", "-fsSL", "--retry", "3", "--max-time", "300", "--create-dirs", "-o", zip, archive,
                        ]), fetched.status == 0,
                        let hashed = run(["shasum", "-a", "256", zip]), hashed.status == 0,
                        hashed.output.hasPrefix(digest),
                        let opened = run(["unzip", "-q", zip, "swiftlint", "-d", tool.path]), opened.status == 0
                    else { return nil }
                    return tool.appendingPathComponent("swiftlint").path
                }
                guard let swiftlint = instrument() else { return Self.unmeasured() }

                guard
                    let linted = run([
                        swiftlint, "lint", "--strict", "--no-cache", "--reporter", "json",
                    ])
                else { return Self.unmeasured() }
                let reported =
                    linted.output.components(separatedBy: "unneeded_synthesized_initializer").count - 1
                guard reported > 0 else { return Self.unmeasured() }

                guard let fixed = run([swiftlint, "--fix", "--no-cache"]), fixed.status == 0 else {
                    return Self.unmeasured()
                }
                guard let mutated = try? String(contentsOf: staged, encoding: .utf8) else { return Self.unmeasured() }
                let surviving = mutated.components(separatedBy: "internal init(value: Int)").count - 1
                return (reported, 6 - surviving)
            #else
                return nil
            #endif
        }

        @Test func `--fix mutates strictly more sites than lint --strict reports`() {
            guard let measured = Self.measure() else { return }
            withKnownIssue(
                "swiftlint --fix corrects enum-nested and extension-declared types that lint never reports"
            ) {
                #expect(
                    measured.corrected == measured.reported,
                    """
                    lint --strict reported \(measured.reported) site(s); --fix mutated \
                    \(measured.corrected). \(measured.corrected - measured.reported) \
                    mutation(s) were applied to code that was never reported as violating.
                    """
                )
            }
        }
    }
#endif
