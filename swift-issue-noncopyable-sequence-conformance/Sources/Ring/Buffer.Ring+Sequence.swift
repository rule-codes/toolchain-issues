import swift_issue_noncopyable_sequence_conformance_Core

protocol P { associatedtype T }

extension S.R: P where T: Copyable {}
