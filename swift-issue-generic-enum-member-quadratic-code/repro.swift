// An enum with N generic parameters, each constrained to a protocol, with one case and one
// closure-returning static property per case. The same enum with concrete payloads is the
// control. Writes both for N = 20, 40 and 80, compiles each with `swiftc -c`, and prints the
// compile time and the object size. N stays below 127, from where the generic enum meets
// another fault (issue 164).
//
// Exit code:
//   1  — bug fired  (the generic object grows more than three times from N = 40 to N = 80)
//   0  — bug absent
//   2  — no verdict (a compile failed)

import Foundation

func source(count: Int, generic: Bool) -> String {
    let indices = 0..<count
    let types = indices.map { generic ? "T\($0)" : "A\($0)" }
    var lines = ["protocol P {}"] + indices.map { "struct A\($0): P {}" }
    let parameters = generic ? "<" + types.map { "\($0): P" }.joined(separator: ", ") + ">" : ""
    lines.append("enum E\(parameters) {")
    lines += indices.map { "  case c\($0)(\(types[$0]))" }
    lines += indices.map {
        "  static var p\($0): ((\(types[$0])) -> Self, (Self) -> \(types[$0])?) "
            + "{ ({ .c\($0)($0) }, { if case .c\($0)(let x) = $0 { x } else { nil } }) }"
    }
    lines.append("}")
    return lines.joined(separator: "\n") + "\n"
}

func find(_ tool: String) -> URL? {
    let path = ProcessInfo.processInfo.environment.first { $0.key.uppercased() == "PATH" }?.value ?? ""
    #if os(Windows)
        let (separator, name): (Character, String) = (";", tool + ".exe")
    #else
        let (separator, name): (Character, String) = (":", tool)
    #endif
    return path.split(separator: separator)
        .map { URL(fileURLWithPath: String($0)).appendingPathComponent(name) }
        .first { FileManager.default.isExecutableFile(atPath: $0.path) }
}

func compile(count: Int, generic: Bool, in directory: URL, with swiftc: URL) -> Int? {
    let name = "\(generic ? "generic" : "concrete")\(count)"
    let input = directory.appendingPathComponent("\(name).swift")
    let output = directory.appendingPathComponent("\(name).o")
    let process = Process()
    process.executableURL = swiftc
    process.arguments = ["-c", "-parse-as-library", input.path, "-o", output.path]
    let clock = ContinuousClock()
    let start = clock.now
    do {
        try source(count: count, generic: generic).write(to: input, atomically: true, encoding: .utf8)
        try process.run()
    } catch {
        print("\(name): \(error)")
        return nil
    }
    process.waitUntilExit()
    let time = clock.now - start
    guard process.terminationStatus == 0,
        let attributes = try? FileManager.default.attributesOfItem(atPath: output.path),
        let size = attributes[.size] as? Int
    else { return nil }
    print("\(generic ? "generic " : "concrete") N = \(count): \(time), \(size) bytes")
    return size
}

let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("generic-enum-\(ProcessInfo.processInfo.processIdentifier)")
guard let swiftc = find("swiftc"),
    (try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)) != nil
else {
    print("no verdict: no swiftc on PATH, or no temporary directory")
    exit(2)
}
var sizes: [Int: Int] = [:]
for count in [20, 40, 80] {
    guard let size = compile(count: count, generic: true, in: directory, with: swiftc),
        compile(count: count, generic: false, in: directory, with: swiftc) != nil
    else {
        print("no verdict: a compile failed")
        exit(2)
    }
    sizes[count] = size
}
try? FileManager.default.removeItem(at: directory)
let fired = Double(sizes[80] ?? 0) > 3 * Double(sizes[40] ?? 0)
print(fired ? "quadratic: the bug fires" : "linear: the bug does not fire")
exit(fired ? 1 : 0)
