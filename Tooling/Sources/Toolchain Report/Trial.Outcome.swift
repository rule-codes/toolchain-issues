extension Trial {
    public enum Outcome: String {
        case fires
        case differs
        case other
        case unrun

        public init(status: Int32, log: String) {
            guard log.contains("Test run with "), !log.contains("Test run with 0 tests") else {
                self = .unrun
                return
            }
            self = status == 0 ? .fires : .differs
        }

        public var sentence: String {
            switch self {
            case .fires: "The bug still fires as the record says."
            case .differs: "The bug does not fire as the record says: it is repaired, or it changed."
            case .other: "The reproducer fails with another message than the record's."
            case .unrun: "No result: the test did not build or did not run."
            }
        }
    }
}
