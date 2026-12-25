import Foundation

func run(_ arguments: [String], in directory: URL, environment: [String: String] = [:]) -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = arguments
    #if os(Windows)
        let path = ProcessInfo.processInfo.environment["Path"] ?? ProcessInfo.processInfo.environment["PATH"] ?? ""
        for folder in path.split(separator: ";") {
            let candidate = URL(fileURLWithPath: String(folder)).appendingPathComponent("\(arguments[0]).exe")
            guard FileManager.default.fileExists(atPath: candidate.path) else { continue }
            process.executableURL = candidate
            process.arguments = Array(arguments.dropFirst())
            break
        }
    #endif
    process.currentDirectoryURL = directory
    var env = ProcessInfo.processInfo.environment
    for (key, value) in environment { env[key] = value }
    process.environment = env
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch {
        print("cannot start \(arguments): \(error)")
        exit(2)
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
}

func must(_ arguments: [String], in directory: URL) -> String {
    let result = run(arguments, in: directory, environment: git)
    guard result.status == 0 else {
        print("step failed (\(arguments.joined(separator: " "))), exit \(result.status):\n\(result.output.suffix(2000))")
        exit(2)
    }
    return result.output
}

let git = [
    "GIT_AUTHOR_NAME": "reproducer", "GIT_AUTHOR_EMAIL": "reproducer@example.com",
    "GIT_COMMITTER_NAME": "reproducer", "GIT_COMMITTER_EMAIL": "reproducer@example.com",
    "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null",
]

let base = FileManager.default.temporaryDirectory
    .appendingPathComponent("issue-79-\(ProcessInfo.processInfo.processIdentifier)")
let dependency = base.appendingPathComponent("B")
let root = base.appendingPathComponent("root")
// swiftlint:disable:next no_try_optional
defer { try? FileManager.default.removeItem(at: base) }

func write(_ text: String, to url: URL) {
    do {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    } catch {
        print("cannot write \(url.path): \(error)")
        exit(2)
    }
}

func dependencyManifest(traits: Bool) -> String {
    """
    // swift-tools-version: 6.1
    import PackageDescription
    let package = Package(name: "B", products: [.library(name: "B", targets: ["B"])], \(traits ? "traits: [\"T\"]," : "") targets: [.target(name: "B")])
    """
}

func rootManifest(traits: Bool) -> String {
    """
    // swift-tools-version: 6.1
    import PackageDescription
    let package = Package(name: "root", dependencies: [.package(url: "\(dependency.absoluteString)", branch: "main"\(traits ? ", traits: [\"T\"]" : ""))], targets: [.executableTarget(name: "root", dependencies: ["B"])])
    """
}

write(dependencyManifest(traits: false), to: dependency.appendingPathComponent("Package.swift"))
write("public let b = 1\n", to: dependency.appendingPathComponent("Sources/B/B.swift"))
_ = must(["git", "init", "-q", "-b", "main"], in: dependency)
_ = must(["git", "add", "-A"], in: dependency)
_ = must(["git", "commit", "-qm", "one"], in: dependency)

write(rootManifest(traits: false), to: root.appendingPathComponent("Package.swift"))
write("import B\nprint(b)\n", to: root.appendingPathComponent("Sources/root/main.swift"))
_ = must(["swift", "package", "resolve"], in: root)

write(dependencyManifest(traits: true), to: dependency.appendingPathComponent("Package.swift"))
write("public let b = 1\n#if T\npublic let t = 2\n#endif\n", to: dependency.appendingPathComponent("Sources/B/B.swift"))
_ = must(["git", "commit", "-qam", "two"], in: dependency)
let newest = must(["git", "rev-parse", "HEAD"], in: dependency).trimmingCharacters(in: .whitespacesAndNewlines)

write(rootManifest(traits: true), to: root.appendingPathComponent("Package.swift"))
let update = run(["swift", "package", "update"], in: root)
let pins = (try? String(contentsOf: root.appendingPathComponent("Package.resolved"), encoding: .utf8)) ?? ""
if update.status != 0, !pins.contains(newest), update.output.contains("B") {
    print("bug fired: swift package update exit \(update.status), the pin is not at \(newest):\n\(update.output.suffix(600))")
    exit(1)
}
if update.status == 0, pins.contains(newest) {
    print("clean: the update moved the branch to \(newest)")
    exit(0)
}
print("no verdict: update exit \(update.status):\n\(update.output.suffix(1500))\n\(pins)")
exit(2)
