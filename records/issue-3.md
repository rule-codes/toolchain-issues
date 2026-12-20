# Record of issue #3: ASTScope verifier aborts: "child overlaps previous child" for two macro-generated attributes

The full text of the issue before it was cut to what is wanted, found, decided and done (20 December 2026 sweep of long issues).

Reproducer: [`swift-issue-astscope-member-attribute-macro-overlapping-scopes`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-astscope-member-attribute-macro-overlapping-scopes)

**Found.** An attached member-attribute macro returns two custom attributes for one member (`@A @A`). An assertions-enabled `swift-frontend` then aborts in ASTScope verification with "child overlaps previous child". The overlap is between the two generated `CustomAttributeScope`s, reported from `ASTScopePrinting.cpp`. The client is `@M struct S { var x: Int }`.

**Where it fires.** The folder says only assertions builds run the ASTScope verifier; release toolchains accept the client, so their clean result says nothing about a fix. The test expects the bug only when `swiftc --version` prints `+assertions`; on a release toolchain the expectation runs unguarded and passes. In the CI run of 1 December 2026, Linux nightly (assertions on) passed, so the trigger ran and the abort fired there. Linux release and macOS also passed, but they have no assertions, so they give no verdict on the bug. Windows passed too; the folder does not say whether that build has assertions, so it is a verdict on the bug only if it does.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder says the bug is not filed upstream, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` aborts in the ASTScope verifier during type checking, after it expands a member-attribute macro.

### Minimal reproduction

Files under `Sources/Reproducer/`:

- `Crash.swift.txt` (44 lines): one file with two roles. Built with `-D PLUGIN`, it is a macro plugin that speaks the compiler's plugin protocol directly, without swift-syntax. Built without the flag, it is the client. It is shown in full below.
- `main.swift`: a standalone probe that runs the same commands and exits 1 when the bug fires.

Use an assertions toolchain.

```swift
#if PLUGIN
// A macro plugin speaking the compiler's plugin protocol directly (no swift-syntax):
// `M` (member attribute) returns "@A @A" for each member; `A` (peer) expands to nothing.
#if os(Windows)
import ucrt
func get(_ p: UnsafeMutableRawPointer, _ n: Int) -> Int { Int(_read(0, p, UInt32(n))) }
func put(_ p: UnsafeRawPointer, _ n: Int) { _ = _write(1, p, UInt32(n)) }
_ = _setmode(0, _O_BINARY)
_ = _setmode(1, _O_BINARY)
#elseif canImport(Darwin)
import Darwin
func get(_ p: UnsafeMutableRawPointer, _ n: Int) -> Int { read(0, p, n) }
func put(_ p: UnsafeRawPointer, _ n: Int) { _ = write(1, p, n) }
#else
import Glibc
func get(_ p: UnsafeMutableRawPointer, _ n: Int) -> Int { read(0, p, n) }
func put(_ p: UnsafeRawPointer, _ n: Int) { _ = write(1, p, n) }
#endif
func take(_ n: Int) -> [UInt8]? {
    var b = [UInt8](repeating: 0, count: n), i = 0
    while i < n {
        let r = b.withUnsafeMutableBytes { get($0.baseAddress! + i, n - i) }
        if r <= 0 { return nil }
        i += r
    }
    return b
}
func send(_ s: String) {
    var n = UInt64(s.utf8.count).littleEndian
    withUnsafeBytes(of: &n) { put($0.baseAddress!, 8) }
    Array(s.utf8).withUnsafeBytes { put($0.baseAddress!, $0.count) }
}
while let h = take(8), let m = take(h.enumerated().reduce(0) { $0 | Int($1.1) << (8 * $1.0) }) {
    let s = String(decoding: m, as: UTF8.self)
    send(s.contains("getCapability")
        ? #"{"getCapabilityResult":{"capability":{"protocolVersion":7}}}"#
        : #"{"expandMacroResult":{"expandedSource":"\#(s.contains("memberAttribute") ? "@A @A" : "")","diagnostics":[]}}"#)
}
#else
@attached(memberAttribute) macro M() = #externalMacro(module: "P", type: "M")
@attached(peer) macro A() = #externalMacro(module: "P", type: "A")

@M struct S { var x: Int }
#endif
```

The harness runs, in order:

```sh
cp Crash.swift.txt repro.swift
swiftc -D PLUGIN repro.swift -o plugin
swiftc -typecheck -load-plugin-executable "$PWD/plugin#P" repro.swift
```
