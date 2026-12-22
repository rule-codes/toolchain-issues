import Testing

#if os(macOS)
    import Foundation
#endif

@Suite
struct Reproducer {

    #if os(macOS)
        static func manifest(
            _ name: String,
            dependencies: [String],
            products: String,
            targets: String
        ) -> String {
            let paths = dependencies.map { ".package(path: \"../\($0)\")" }.joined(separator: ", ")
            return """
                // swift-tools-version: 6.4
                import PackageDescription

                let package = Package(
                    name: "\(name)",
                    products: [\(products)],
                    dependencies: [\(paths)],
                    targets: [\(targets)]
                )

                """
        }

        static var files: [String: String] {
            [
                "pa/Package.swift": manifest(
                    "pa",
                    dependencies: [],
                    products: #".library(name: "A", targets: ["A"])"#,
                    targets: #".target(name: "A")"#
                ),
                "pa/Sources/A/A.swift": """
                public struct Thing: Equatable {
                    public var x: Int
                    public init(x: Int) { self.x = x }
                }

                """,
                "pb/Package.swift": manifest(
                    "pb",
                    dependencies: ["pa"],
                    products: #".library(name: "B", targets: ["B"])"#,
                    targets: #".target(name: "B", dependencies: [.product(name: "A", package: "pa")])"#
                ),
                "pb/Sources/B/B.swift": """
                @_exported import A

                public func makeB() -> Thing { Thing(x: 1) }

                """,
                "pc/Package.swift": manifest(
                    "pc",
                    dependencies: ["pb"],
                    products: #".library(name: "C", targets: ["C"])"#,
                    targets: #".target(name: "C", dependencies: [.product(name: "B", package: "pb")])"#
                ),
                "pc/Sources/C/C.swift": """
                import B

                public func makeC() -> Thing { Thing(x: 2) }
                public func same() -> Bool { makeC() == makeB() }

                """,
                "pd/Package.swift": manifest(
                    "pd",
                    dependencies: ["pc"],
                    products: #".library(name: "Dyn", type: .dynamic, targets: ["Dyn"])"#,
                    targets: #".target(name: "Dyn", dependencies: [.product(name: "C", package: "pc")])"#
                ),
                "pd/Sources/Dyn/Dyn.swift": """
                import C

                public func dyn() -> Bool { same() }

                """,
                "root/Package.swift": manifest(
                    "root",
                    dependencies: ["pc", "pd"],
                    products: "",
                    targets: """
                        .target(name: "Own", dependencies: [.product(name: "C", package: "pc")]),
                        .testTarget(name: "OwnTests", dependencies: ["Own", .product(name: "Dyn", package: "pd")])
                        """
                ),
                "root/Sources/Own/Own.swift": """
                import C

                public func own() -> Bool { same() }

                """,
                "root/Tests/OwnTests/OwnTests.swift": """
                import Dyn
                import Own
                import Testing

                @Test func both() { #expect(own() == dyn()) }

                """,
            ]
        }

        static func bugFires() -> Bool? {
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-98-\(ProcessInfo.processInfo.processIdentifier)")
            defer {
                do { try FileManager.default.removeItem(at: work) } catch {}
            }
            do {
                for (path, text) in files {
                    let url = work.appendingPathComponent(path)
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try text.write(to: url, atomically: true, encoding: .utf8)
                }
            } catch {
                Issue.record("could not stage the reproduction: \(error)")
                return nil
            }
            let root = work.appendingPathComponent("root")
            let native = run(
                ["swift", "build", "--build-tests", "--build-system", "native", "--scratch-path", ".native"],
                in: root,
                seconds: 900
            )
            guard !native.timedOut, native.status == 0 else {
                Issue.record("the native build, the control, did not succeed (exit \(native.status)):\n\(native.output.suffix(3000))")
                return nil
            }
            let build = run(["swift", "build", "--build-tests", "--scratch-path", ".default"], in: root, seconds: 900)
            guard !build.timedOut else {
                Issue.record("the default build did not end:\n\(build.output.suffix(3000))")
                return nil
            }
            if build.status == 0 { return false }
            if build.output.contains("Undefined symbols"), build.output.contains("A.Thing.init(x: Swift.Int)") {
                return true
            }
            Issue.record("the default build failed another way (exit \(build.status)):\n\(build.output.suffix(3000))")
            return nil
        }

        static func run(
            _ command: [String],
            in directory: URL,
            seconds: Double
        )
            -> (status: Int32, output: String, timedOut: Bool)
        {
            let log = directory.appendingPathComponent("output-\(UUID().uuidString).txt")
            let handle: FileHandle
            do {
                try Data().write(to: log)
                handle = try FileHandle(forWritingTo: log)
            } catch {
                return (-1, "could not create \(log.path): \(error)", false)
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = command
            process.currentDirectoryURL = directory
            process.standardOutput = handle
            process.standardError = handle
            do { try process.run() } catch { return (-1, "could not launch \(command): \(error)", false) }
            let deadline = Date().addingTimeInterval(seconds)
            while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            let timedOut = process.isRunning
            if timedOut { process.terminate() }
            process.waitUntilExit()
            let output: String
            do {
                try handle.close()
                output = try String(contentsOf: log, encoding: .utf8)
            } catch {
                output = "could not read \(log.path): \(error)"
            }
            return (process.terminationStatus, output, timedOut)
        }
    #endif

    @Test
    func reproducer() {
        #if os(macOS)
            guard let fired = Self.bugFires() else {
                Issue.record("no verdict: the reproduction could not be staged, built or run here (a reason recorded above, if any, says why)")
                return
            }
            withKnownIssue(
                "https://github.com/rule-codes/toolchain-issues/issues/98",
                { #expect(fired == false) }
            )
        #else
            print("not applicable: the record's link failure happens with SwiftPM on macOS only; Linux builds the same packages")
        #endif
    }
}
