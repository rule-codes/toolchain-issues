import Testing

#if canImport(Glibc) || canImport(Musl) || canImport(Darwin)
    import Foundation
#endif

#if os(macOS)
    @Suite struct `SwiftLint Redundant Nil Coalescing Double Optional` {
        @Suite struct Unit {}
    }

    extension `SwiftLint Redundant Nil Coalescing Double Optional`.Unit {

        static func unmeasured<T>(sourceLocation: SourceLocation = #_sourceLocation) -> T? {
            Issue.record("no measurement: SwiftLint could not be had or a control failed here", sourceLocation: sourceLocation)
            return nil
        }

        static func measure() -> (compilesAfterFix: Bool, lintCleanAfterFix: Bool)? {
            #if os(macOS)
                let sources = URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .appendingPathComponent("Sources/Reproducer")

                let work = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent(
                        "swiftlint-nil-coalescing-test-\(ProcessInfo.processInfo.processIdentifier)"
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

                guard let before = run(["swiftc", "-typecheck", "-swift-version", "6", staged.path]),
                    before.status == 0
                else { return Self.unmeasured() }

                guard
                    let linted = run([
                        swiftlint, "lint", "--strict", "--no-cache", "--reporter", "json",
                    ])
                else { return Self.unmeasured() }
                guard linted.output.components(separatedBy: "redundant_nil_coalescing").count - 1 >= 2
                else { return Self.unmeasured() }

                guard let fixed = run([swiftlint, "--fix", "--no-cache"]), fixed.status == 0 else {
                    return Self.unmeasured()
                }
                guard let after = run(["swiftc", "-typecheck", "-swift-version", "6", staged.path])
                else { return Self.unmeasured() }
                guard let recheck = run([swiftlint, "lint", "--strict", "--no-cache"]) else {
                    return Self.unmeasured()
                }

                return (after.status == 0, recheck.status == 0)
            #else
                return nil
            #endif
        }

        @Test func `the redundant_nil_coalescing correction turns compiling code into a compile error`() {
            guard let measured = Self.measure() else { return }
            withKnownIssue(
                "swiftlint --fix deletes the `?? nil` that flattens a double optional"
            ) {
                #expect(
                    measured.compilesAfterFix,
                    """
                    the fixture compiled before `swiftlint --fix` and does not compile after it. \
                    lint reports the broken fixture clean: \(measured.lintCleanAfterFix).
                    """
                )
            }
        }
    }
#endif
