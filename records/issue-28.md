# Record of issue #28: Move checker treats a ~Copyable get requirement read through a protocol as a borrow

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-noncopyable-get-requirement-borrow`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-noncopyable-get-requirement-borrow)

**Found.** A protocol requires `var s: S { get }`, where `S` is `~Copyable`. Reading the property through a generic `some P` value and binding it (`let s = p.s`) fails with "is borrowed and cannot be consumed". The compiler treats the result of the `get` requirement as a borrow, not as an owned value.

**Where it fires.** The folder does not limit the bug to a platform or toolchain. The test expects it everywhere (`when: { true }`). In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS, Windows) passed, so the trigger ran and the bug fired on each of them.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` emits the error from the move checker, which sees the value produced for the protocol's `get` requirement as borrowed.

### Upstream action

New issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: no
requires: is borrowed and cannot be consumed
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
Posted by `issue-check 28 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift noncopyable get requirement borrowed cannot be consumed`: no results
- `gh search prs --repo swiftlang/swift noncopyable get requirement borrowed cannot be consumed`: #93921 open [SILGen] Borrow a copyable borrow accessor result in place

Verdict: no duplicate found. #93921 (open PR) changes borrow accessors, not get requirements read through a protocol. New issue.

### Minimal reproduction

```swift
struct S: ~Copyable {}
protocol P { var s: S { get } }
func f(_ p: some P) { let s = p.s }
```

```sh
swiftc -c repro.swift -o repro.o
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 --require 'is borrowed and cannot be consumed' -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 91 → 91 bytes (3 lines) in 3 steps, 26 runs, 2 passes (last pass kept nothing: fixed point), 4 s. The input was the hand-reduced file of the earlier draft; the reducer changed nothing.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove (a Copyable `S`, a method requirement, or `_ = p.s` compile). All claims in the draft held.

### Upstream draft

**Title:** `var x: NC { get }` protocol requirement of `~Copyable` type is lowered as a borrow, so `let s = p.s` is rejected

### Description
A protocol requires `var s: S { get }`, where `S` is `~Copyable`. Binding the property through a generic value (`let s = p.s`) fails in the move checker with "'p.s' is borrowed and cannot be consumed". SILGen calls the requirement through `#P.s!read`, a `@yield_once` coroutine that yields `@guaranteed S`, so the `get` requirement is treated as a borrowing read and not as a getter that returns an owned value. SE-0474 (Yielding accessors), footnote 2, describes this: "While the compiler does currently accept such code, it does so by interpreting that `get` as a `yielding borrow`, which is a bug."

Actual result:
```
repro.swift:3:33: error: 'p.s' is borrowed and cannot be consumed
3 | func f(_ p: some P) { let s = p.s }
  |                                 |- error: 'p.s' is borrowed and cannot be consumed
  |                                 `- note: consumed here
```

### Reproduction
```swift
struct S: ~Copyable {}
protocol P { var s: S { get } }
func f(_ p: some P) { let s = p.s }
```

```sh
swiftc -c repro.swift -o repro.o
```

### Expected behavior
The file compiles (with only an "unused value" warning). A `get` requirement returns an owned value, so the result can be bound.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```
macOS 27.2, arm64.

### Additional information
What the failure needs:
- `any P` in place of `some P` fails the same way.
- A method requirement `func s() -> S` in place of the property compiles.
- The same computed property on a concrete struct, read without a protocol, compiles.
- `_ = p.s` (no binding, so no consumption) compiles.
- `swiftc -emit-silgen` shows `witness_method $τ_0_0, #P.s!read`, which yields `@guaranteed S`.

Toolchains checked earlier (Ubuntu 24.04 x86_64, 3 December 2026):
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: fails with the error above.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: fails the same way.
- Apple Swift 6.4.2, macOS arm64; Swift 6.4.3, Windows: fails the same way.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed.

