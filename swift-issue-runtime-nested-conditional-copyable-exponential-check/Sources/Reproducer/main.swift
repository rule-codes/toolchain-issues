// rule-codes/toolchain-issues#112. Prints the time the runtime takes to check
// `[T<depth>]`, where T<depth> is `One` nested <depth> levels deep and `One` is
// Copyable only where its parameter is.
//
// Exit code:
//   1  — bug fired  (depth 20 takes more than 64 times as long as depth 10)
//   0  — bug absent

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#elseif os(Windows)
    import ucrt
#endif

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

let clock = ContinuousClock()
let times: [(depth: Int, time: Duration)] = [
    (10, clock.measure { _ = String(describing: [T10].self) }),
    (12, clock.measure { _ = String(describing: [T12].self) }),
    (14, clock.measure { _ = String(describing: [T14].self) }),
    (16, clock.measure { _ = String(describing: [T16].self) }),
    (18, clock.measure { _ = String(describing: [T18].self) }),
    (20, clock.measure { _ = String(describing: [T20].self) }),
]
for (depth, time) in times { print("depth \(depth): \(time)") }

let fired = times[5].time > times[0].time * 64
print(fired ? "exponential: the bug fires" : "linear: the bug does not fire")
exit(fired ? 1 : 0)
