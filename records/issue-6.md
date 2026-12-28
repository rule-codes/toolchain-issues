# Record of issue #6: Type checker rejects valid code when a conditional typealias shadows an outer generic parameter

The full text of the issue before it was cut to what is wanted, found, decided and done (28 December 2026).

Reproducer: [`swift-issue-conditional-extension-typealias-name-capture`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-conditional-extension-typealias-name-capture)

**Found.** The compiler rejects valid source at `-typecheck`. A conditional extension of a nested type declares a typealias with the same name as a generic parameter of the enclosing type (`Element`). References to that generic parameter inside the nested type are then captured by the conditional typealias. The compiler checks the extension's `where` condition against the open generic argument and reports "error: type 'Substrate' does not conform to protocol 'P'" on a stored property that never asked for the conditional member.

**Where it fires.** The folder records the rejection on Swift 6.3.2 (the Xcode default), on the 6.4-dev snapshot of 2026-03-16 and on the 6.5-dev snapshot of 2026-05-27; the two snapshots have assertions on, and no assertion fires. The test expects the bug everywhere (`when: { true }`). In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS, Windows) passed, so the trigger ran and the bogus error appeared on each of them.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** swiftlang/swift#89684, open and assigned. A maintainer answered on 7 July 2026 that name lookup runs before generic requirements are checked. Whether the code should compile is open; the error itself is wrong in what it leaves out.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` gives a misleading diagnostic during type checking (`-typecheck`): lookup finds the conditional typealias, and the error names neither the typealias nor its requirement.

### Upstream action

Comment on an existing open issue

### Crash signature

```text
Signature of repro.swift (exit 1):
crashed: no
requires: type 'T' does not conform to protocol 'Error'
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

### Duplicate search

Run on 2026-12-28, open and closed:

- `gh search issues "typealias where clause does not conform shadow generic parameter" --repo swiftlang/swift`
- `gh search issues "type_does_not_conform typealias lookup" --repo swiftlang/swift`
- `gh search prs "typealias requirements unqualified lookup" --repo swiftlang/swift`
- `gh search prs "constrained extension typealias lookup" --repo swiftlang/swift`

These four gave nothing. An earlier search the same day considered swiftlang/swift#87448 (the `~Copyable` case, where no `where` is visible), #86669, #54463, #50805 and #72461; none is the same.

Verdict: our own open report is swiftlang/swift#89684; the comment goes there.

### Minimal reproduction

```swift
struct S<T> { let x: Int; typealias Int = Bool where T: Error }
```

```sh
swiftc -typecheck repro.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce` on the main snapshot: 64 → 64 bytes, 2 steps, 17 runs, last pass kept nothing (fixed point). It started from the form reduced by hand from `Reject.swift.txt`.

Each ingredient removed alone: without the `where` clause, the stored property or the typealias it compiles; without the type parameter it fails with another error. `where T: AnyObject` and `where T == Never` give an error that names the typealias, with a note.

Independent review: on 2026-12-28 a fresh agent reproduced it from the draft alone on all three toolchains and found no ingredient to remove. It corrected two sentences about row 4 of the report; the new sentences were compiled on all three. Two earlier reviews the same day led to the one-line form.

### Upstream draft

Here is a smaller example of the same problem, in a single declaration:

```swift
struct S<T> { let x: Int; typealias Int = Bool where T: Error }
```

```sh
swiftc -typecheck repro.swift
```

Swift 6.4.4 and the 6.5 and main snapshots of 2026-12-11 all report this one error, with no note:

```
repro.swift:1:22: error: type 'T' does not conform to protocol 'Error'
```

The error points at the type of `x`. It doesn't say that `Int` was found as the member typealias, or that the requirement comes from that typealias. Other kinds of requirement do get this. With `where T: AnyObject` in the same place:

```
error: 'S<T>.Int' (aka 'Bool') requires that 'T' be a class type
note: requirement specified as 'T' : 'AnyObject' [with T = T]
```

So a clearer diagnostic for a requirement like `T: Error` would already help a lot, even if name lookup keeps working as it does now.

I also need to correct my report. I wrote that rows 3 and 4 of the table can't both be intended, but they can. In an extension of `Outer.Inner`, `Element` resolves to the generic parameter even when the member typealias is unconditional, so row 4 never reaches the typealias. In the body of `Inner`, the member is found first. With an outer type such as `Int` instead of a generic parameter, a use in a separate extension fails in the same way as in the body. And an unconditional typealias named `Int` in the example simply makes `x` a `Bool`, so rejecting the conditional one is defensible.

The reproducer link in the report no longer works; the example above replaces it.

(I used an AI assistant to reduce the example, run these checks and draft this comment.)

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Approved by Coen: 2026-12-28, "You may post the comments for me. I instruct you to." Posted: https://github.com/swiftlang/swift/issues/89684#issuecomment-8146335167


