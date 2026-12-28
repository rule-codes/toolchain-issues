extension Trial {
    public struct State: Equatable {
        public static var opening: String { "<!-- trial " }

        public var results: [Line: Result]
        public var reading: Set<Line>

        public struct Result: Equatable {
            public var outcome: Outcome
            public var revision: String

            public init(outcome: Outcome, revision: String) {
                self.outcome = outcome
                self.revision = revision
            }
        }

        public init(results: [Line: Result] = [:], reading: Set<Line> = []) {
            self.results = results
            self.reading = reading
        }

        public init(marker: String) {
            self.init()
            guard marker.hasPrefix(Self.opening) else { return }
            for word in marker.dropFirst(Self.opening.count).split(separator: " ") {
                let pair = word.split(separator: "=")
                guard pair.count == 2 else { continue }
                if pair[0] == "read" {
                    reading = Set(pair[1].split(separator: ",").compactMap { Line(rawValue: String($0)) })
                    continue
                }
                let value = pair[1].split(separator: "@")
                guard value.count == 2, let line = Line(rawValue: String(pair[0])), let outcome = Outcome(rawValue: String(value[0])) else { continue }
                results[line] = Result(outcome: outcome, revision: String(value[1]))
            }
        }

        public var marker: String {
            var words = results.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue)=\($0.value.outcome.rawValue)@\($0.value.revision)" }
            if !reading.isEmpty { words.append("read=" + reading.map(\.rawValue).sorted().joined(separator: ",")) }
            return Self.opening + words.joined(separator: " ") + " -->"
        }

        public func reads(_ trial: Trial) -> Bool {
            guard reading.contains(trial.line), let last = results[trial.line] else { return false }
            return last.revision != trial.revision
        }

        public func changes(by trial: Trial) -> Bool {
            if reads(trial) { return true }
            guard let last = results[trial.line] else { return true }
            if last.outcome == .other, trial.outcome == .fires { return last.revision != trial.revision }
            return last.outcome != trial.outcome
        }

        public func changed(by trials: [Trial]) -> [Trial] {
            let fired = trials.contains { $0.outcome == .fires }
            return trials.filter { trial in
                trial.line != .stable
                    && (trial.outcome != .differs || fired || results[trial.line].map { $0.outcome != .unrun } == true)
                    && changes(by: trial)
            }
        }

        public func comment(on trials: [Trial], run: String?) -> String? {
            let changed = changed(by: trials)
            guard !changed.isEmpty else { return nil }
            var next = self
            for trial in changed {
                if reads(trial) { next.reading.remove(trial.line) }
                next.results[trial.line] = Result(outcome: trial.outcome, revision: trial.revision)
            }
            let link = run.map { " ([run](\($0)))" } ?? ""
            var text = [
                next.marker,
                "**Result on the Swift test versions**\(link), Linux x86_64, release build:",
                "",
                "| Version | `swift --version` | Result |",
                "|---|---|---|",
            ]
            text += changed.map { "| \($0.line.rawValue) | \($0.version) | \($0.outcome.sentence) |" }
            for trial in changed where reads(trial) || trial.outcome != .fires {
                let tail = trial.log.split(separator: "\n", omittingEmptySubsequences: false).suffix(40).joined(separator: "\n")
                guard !tail.isEmpty else { continue }
                let why = reads(trial) ? "judge this one by reading, not only by pass or fail" : "end of the log"
                text += ["", "On \(trial.line.rawValue), \(why):", "", "~~~~text", String(tail.suffix(6000)), "~~~~"]
            }
            return text.joined(separator: "\n")
        }
    }
}
