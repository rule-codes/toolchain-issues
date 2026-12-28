extension Trial {
    public enum Outcome: String {
        case fires
        case differs
        case other
        case unrun

        public init(status: Int32, log: String) {
            let lines = log.split(whereSeparator: \.isNewline)
            guard let summary = lines.last(where: { $0.contains("Test run with ") }), !summary.contains("Test run with 0 tests") else {
                self = .unrun
                return
            }
            if status == 0 {
                self = summary.contains("known issue") ? .fires : .differs
                return
            }
            let issues = lines.filter { $0.contains(" recorded an issue at ") }
            if !issues.isEmpty, issues.allSatisfy({ $0.hasSuffix("Known issue was not recorded") }) {
                self = .differs
            } else if !issues.isEmpty, issues.allSatisfy({ $0.hasSuffix("Expectation failed: fired == false") }) {
                self = .fires
            } else {
                self = .other
            }
        }

        public var sentence: String {
            switch self {
            case .fires: "The bug still fires as the record says."
            case .differs: "The bug does not fire as the record says: it is repaired, or it changed."
            case .other: "The test ended without the record's result: the reproducer fails another way, or could not be built or run."
            case .unrun: "No result: the test did not build or did not run."
            }
        }
    }
}
