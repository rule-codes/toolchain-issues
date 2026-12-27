public import Foundation

public struct Trial: Equatable {
    public var record: Int
    public var line: Line
    public var version: String
    public var outcome: Outcome
    public var log: String

    public init(record: Int, line: Line, version: String, outcome: Outcome, log: String = "") {
        self.record = record
        self.line = line
        self.version = version
        self.outcome = outcome
        self.log = log
    }

    public init?(directory: URL) {
        func text(_ name: String) -> String? {
            guard let data = FileManager.default.contents(atPath: directory.appendingPathComponent(name).path) else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
        func word(_ name: String) -> String? { text(name)?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let record = word("record").flatMap({ Int($0) }),
            let line = word("line").flatMap({ Line(rawValue: $0) }),
            let status = word("status").flatMap({ Int32($0) }),
            let version = text("version")?.split(separator: "\n").first(where: { $0.contains("Swift version") })
        else { return nil }
        let log = text("log") ?? ""
        self.init(record: record, line: line, version: String(version), outcome: Outcome(status: status, log: log), log: log)
    }

    public var revision: String {
        guard let found = version.firstMatch(of: /Swift ([0-9a-f]{10,})\)/) else { return "unknown" }
        return String(found.1)
    }

    public static func all(in directory: URL) -> [Trial] {
        let entries = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        var trials: [Trial] = []
        while let entry = entries?.nextObject() as? URL {
            guard entry.lastPathComponent == "record" else { continue }
            if let trial = Trial(directory: entry.deletingLastPathComponent()) { trials.append(trial) }
        }
        return trials.sorted { ($0.record, $0.line.rawValue) < ($1.record, $1.line.rawValue) }
    }
}
