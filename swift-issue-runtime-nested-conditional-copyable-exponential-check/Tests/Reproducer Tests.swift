import Testing

// rule-codes/toolchain-issues#112. The runtime checks a conditional Copyable
// conformance of a nested generic type again at each level, about twice per level,
// so demangling `[One<One<...<Int>...>>]` takes time 2^depth. Depth 20 takes about
// 1000 times as long as depth 10; a linear check takes about twice as long.

struct One<P: ~Copyable>: ~Copyable {}
extension One: Copyable where P: Copyable {}

typealias T0 = Int
typealias T1 = One<T0>
typealias T2 = One<T1>
typealias T3 = One<T2>
typealias T4 = One<T3>
typealias T5 = One<T4>
typealias T6 = One<T5>
typealias T7 = One<T6>
typealias T8 = One<T7>
typealias T9 = One<T8>
typealias T10 = One<T9>
typealias T11 = One<T10>
typealias T12 = One<T11>
typealias T13 = One<T12>
typealias T14 = One<T13>
typealias T15 = One<T14>
typealias T16 = One<T15>
typealias T17 = One<T16>
typealias T18 = One<T17>
typealias T19 = One<T18>
typealias T20 = One<T19>

@Suite
struct RuntimeNestedConditionalCopyableExponentialCheckReproducer {
    @Test
    func reproducer() {
        let clock = ContinuousClock()
        let shallow = clock.measure { _ = String(describing: [T10].self) }
        let deep = clock.measure { _ = String(describing: [T20].self) }

        withKnownIssue("rule-codes/toolchain-issues#112 — runtime: nested conditional Copyable check takes time 2^depth") {
            #expect(deep < shallow * 64, "depth 10: \(shallow), depth 20: \(deep)")
        }
    }
}
