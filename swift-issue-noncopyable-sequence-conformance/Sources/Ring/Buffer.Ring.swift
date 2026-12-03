import swift_issue_noncopyable_sequence_conformance_Core

extension S where T: ~Copyable {
    public struct R {
        var p: UnsafePointer<T>
    }
}
