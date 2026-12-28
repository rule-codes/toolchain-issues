# Record of issue #58: SILGen crashes on a throw of the function's typed error inside a catch for a different error type

The full text of the issue before it was cut to what is wanted, found, decided and done (28 December 2026). The text it held before an earlier cut the same day follows it.

Reproducer: [`swift-issue-typed-throws-catch-clause-error-conversion`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-typed-throws-catch-clause-error-conversion). Full record: [records/issue-58.md](https://github.com/rule-codes/toolchain-issues/blob/main/records/issue-58.md).

**Found.** In a function with a typed error, a `catch` clause that casts the `do` block's error to its own type and binds a name (`catch let e as E2`) breaks the compiler. The failing step is the rethrow on the fall-through path, which converts `E2` to the function's `E1`; no `throw` in the clause is needed. On 28 December 2026, Swift 6.4.4 crashed in 27 of 30 runs on macOS, and the 6.5.x and main snapshots of 11 December stopped with `INTERNAL ERROR: feature not implemented: throw conversion from 'E2' to 'E1'`.

**Wanted.** The compiler accepts the code or rejects it with a normal diagnostic. Whether the code is valid is open: an upstream maintainer says a cast pattern is not exhaustive.

**Decided.** Reported upstream as swiftlang/swift#92215, the same fault as swiftlang/swift#86463. The comment on #92215 that joins the two reports was posted on 28 December 2026.

**Done when.** A Swift release no longer crashes or prints the internal error and the folder's test records that the bug no longer fires.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` crashes or stops with an internal error in SILGen.

### Upstream action

Comment on an existing open issue

### Crash signature

```text
Signature of repro.swift (exit 1):
crashed: no
requires: throw conversion from 'E2' to 'E1'
```

Taken on the main snapshot. Swift 6.4.4 crashes instead, while SILGen emits `f()`.

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | different crash: no internal error, but a crash in SILGen in 27 of 30 runs |

The rows of the two snapshots are as `issue-check --matrix` gave them. The row of 6.4.4 was set by hand from 30 runs: the tool looks for the text of the internal error, which 6.4.4 does not print.

### Duplicate search

Run on 2026-12-28, open and closed:

- `gh search issues "throw conversion from" --repo swiftlang/swift`: #86463 (open), #89431 (closed as a duplicate)
- `gh search issues "emitCatchDispatch" --repo swiftlang/swift`: #92215 (open), #81119 (incomplete error handling, another form)
- `gh search prs "throw conversion typed throws" --repo swiftlang/swift`: none
- `gh search prs "typed throws catch exhaustive" --repo swiftlang/swift`: none

Verdict: swiftlang/swift#92215 and swiftlang/swift#86463 report the same fault and neither names the other; the comment goes on #92215.

### Minimal reproduction

```swift
enum E1: Error {}
enum E2: Error {}
func g() throws(E2) {}
func f() throws(E1) {
    do { try g() } catch let e as E2 {}
}
```

```sh
swiftc -c repro.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce` on the main snapshot: 123 → 123 bytes, 3 steps, 39 runs, last pass kept nothing (fixed point).

`catch is E2` compiles on both snapshots and crashes Swift 6.4.4 (26 of 30 runs). A plain `catch` compiles on all three.

On both snapshots `catch _ as E2` compiles too, so the binding `let e` is needed there.

Independent review: on 2026-12-28 a fresh agent reproduced it from the draft alone and found no ingredient to remove. It asked for the difference with `catch is E2` on the snapshots and for the earlier two-module report in swiftlang/swift#86463; both were added and compiled.

### Upstream draft

This looks like the same failure as #86463. The `throw` inside the `catch` isn't needed for it:

```swift
enum E1: Error {}
enum E2: Error {}
func g() throws(E2) {}
func f() throws(E1) {
    do { try g() } catch let e as E2 {}
}
```

```sh
swiftc -c repro.swift
```

On macOS (arm64), for this example and for the one in the report:

- Swift 6.4.4 crashes in SILGen: 27 of 30 runs for this example, 30 of 30 for the one in the report.
- The 6.5 and main snapshots of 2026-12-11 no longer crash, but stop with `INTERNAL ERROR: feature not implemented: throw conversion from 'E2' to 'E1'` (for the report's example, with its own type names).
- `swiftc -typecheck` accepts both examples on all three.

A maintainer explained in #86463 that `catch is E2` counts as a pattern that can fail, so the `do` still rethrows `E2` implicitly, and that such code shouldn't type check. `catch let e as E2` seems to follow the same rule, and a plain `catch` compiles on all three.

One difference: on both snapshots `catch is E2` and `catch _ as E2` now compile, while `catch let e as E2` still fails. That last form was already reported in #86463 for code in two modules; as the example shows, it also fails in a single file.

(I used an AI assistant to reduce the example, run these checks and draft this comment.)

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Approved by Coen: 2026-12-28, "You may post the comments for me. I instruct you to." Posted: https://github.com/swiftlang/swift/issues/92215#issuecomment-8146347136




## Text before the earlier cut

Reproducer: [`swift-issue-typed-throws-catch-clause-error-conversion`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-typed-throws-catch-clause-error-conversion)

**Found.** A function declared `throws(Outer)` has a `do` block that throws `Inner`, and a `catch let error as Inner` clause that throws `Outer.x`. SILGen emits that `throw` against the `do` block's thrown type (`Inner`) instead of the function's (`Outer`), and the compiler fails. The folder records four forms of the same defect:
- 6.3.3-RELEASE: signal 11 in `SILGenFunction::emitExistentialErasure`, reached from `emitThrow` inside `emitCatchDispatch`. This build has no assertions, and the crash happened in 11 of 12 attempts (macOS arm64, 2026-07-30).
- Apple Swift 6.4: `Assertion failed: (FormalConcreteType->isBridgeableObjectType())`, in `createInitExistentialRef`, `SILBuilder.h:2244`.
- 6.4.x-snapshot-2026-07-23 (assertions on): `Assertion failed: (destErrorType == SILType::getExceptionType(...))`, in `emitThrow`, `SILGenStmt.cpp:1758`.
- main-snapshot-2026-07-11 (6.5-dev): no crash, but `INTERNAL ERROR: feature not implemented: throw conversion from 'Inner' to 'Outer'`.

Two things are needed: the enclosing `throws(Outer)` (an untyped `throws` compiles) and a concrete-type catch pattern, `as Inner` or `is Inner` (a bare `catch` compiles). An initializer, optimization (`-Onone` and `-O` behave the same), whole-module mode and more than one module are not needed.

**Where it fires.** The folder says the defect was not fixed on any tested toolchain on 2026-07-30, and the test expects it on every platform (`when: { true }`). The harness compiles up to three times and counts the bug as fired when the output contains "While silgen" or "INTERNAL ERROR: feature not implemented: throw conversion". In the CI run of 1 December 2026 it fired on all four legs (Linux release and nightly, macOS, Windows); the run does not record which form each showed.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` crashes or stops with an internal error during SILGen of `g()`.

### Minimal reproduction

```swift
enum Inner: Error { case a }

enum Outer: Error { case x }

func make() throws(Inner) { throw .a }

// Load-bearing: `throws(Outer)` — an untyped `throws` here is clean.
func g() throws(Outer) {
    do {
        try make()
    // Load-bearing: a concrete-type catch pattern (`as Inner`, or `is Inner`).
    // A bare `catch` is clean. The pattern must be exhaustive for the do
    // block's thrown type; `catch Inner.a` is not, and is diagnosed rather
    // than crashing.
    } catch let error as Inner {
        _ = error
        // The crash site: the enclosing function's error type, thrown from
        // inside a catch clause whose do block throws a different one.
        throw Outer.x
    }
}
```

```sh
swiftc -swift-version 6 -parse-as-library -c Crash.swift -o Crash.o
```

### Upstream, checked 25 December 2026

Reported upstream as swiftlang/swift#92215, and the same fault as swiftlang/swift#86463. The `throw Outer.x` inside the clause is not load-bearing: the reproduction fails the same way without it, so the failing conversion is the implicit rethrow of the pattern `as Inner`. On the 6.5.x and main snapshots, `catch is Inner {}` compiles and `catch let error as Inner` still fails. A maintainer says on #86463 that a cast pattern is not exhaustive, so whether this code is valid at all is open; the comment in the reproduction that calls the pattern exhaustive is not established.

Run on Linux x86_64: Swift 6.4.4, and the 6.5.x and main snapshots of 2026-12-11.

### Upstream, reviewed 27 December 2026

A comment on #92215 is worth posting: neither report names the other, and #92215 does not say that the `throw` in the clause is not needed. The smallest form:

```swift
enum E1: Error {}
enum E2: Error {}
func g() throws(E2) {}
func f() throws(E1) {
    do { try g() } catch let e as E2 { _ = e }
}
```

6.4.4 crashes in `emitExistentialErasure`, from `emitThrow`, from `emitCatchDispatch`. Both snapshots print `repro.swift:5:5: error: INTERNAL ERROR: feature not implemented: throw conversion from 'E2' to 'E1'`, and print the same error for the example in #92215. `catch is E2 {}` crashes 6.4.4 and compiles on both snapshots.

Run on Linux x86_64 with Swift 6.4.4 and the 6.5.x and main snapshots of 2026-12-11, the newest swift.org listed on that day. Nothing was posted upstream.

---
_Generated by [Claude Code](https://claude.ai/code)_
