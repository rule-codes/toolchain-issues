// On Linux swiftc, and so `swift build` and `swift test`, links with ld.gold although the
// toolchain ships ld.lld. Writes a program with debug information, links it once with the
// driver's choice to read which linker that is, then three times with each of the two and
// prints the fastest time of each.
//
// Exit code:
//   1  — bug fired  (the driver's own choice is ld.gold)
//   0  — bug absent
//   2  — no verdict (a step failed)

import Foundation

func run(_ arguments: [String]) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["swiftc"] + arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
        try process.run()
    } catch {
        print("swiftc: \(error)")
        return nil
    }
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        print(output.suffix(3000))
        return nil
    }
    return output
}

func stop(_ reason: String) -> Never {
    print("no verdict: \(reason)")
    exit(2)
}

let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("link-\(ProcessInfo.processInfo.processIdentifier)")
let source = (0..<150).map {
    "struct S\($0): Codable, Hashable { var a: Int; var b: [String: [Int]]; var c: String? }"
}
let input = directory.appendingPathComponent("main.swift").path
let object = directory.appendingPathComponent("main.o").path
let program = directory.appendingPathComponent("program").path
do {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try (source.joined(separator: "\n") + "\n").write(toFile: input, atomically: true, encoding: .utf8)
} catch {
    stop("\(error)")
}
guard run(["-g", "-wmo", "-module-name", "M", "-c", input, "-o", object]) != nil else { stop("the compile failed") }
guard let chosen = run([object, "-o", program, "-Xclang-linker", "-v"]) else { stop("the link failed") }
let clock = ContinuousClock()
for linker in ["gold", "lld"] {
    var times: [Duration] = []
    for _ in 1...3 {
        let start = clock.now
        guard run([object, "-o", program, "-use-ld=\(linker)"]) != nil else { stop("the link with \(linker) failed") }
        times.append(clock.now - start)
    }
    print("ld.\(linker): \(times.min() ?? .zero)")
}
try? FileManager.default.removeItem(at: directory)
let fired = chosen.contains("/ld.gold\"")
print(fired ? "gold: the bug fires" : "not gold: the bug does not fire")
exit(fired ? 1 : 0)
