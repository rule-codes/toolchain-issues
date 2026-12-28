# Record of issue #24: Type checker says "failed to produce diagnostic" for an ambiguous call inside an ambiguous call

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-nested-ambiguity-failed-to-produce-diagnostic`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-nested-ambiguity-failed-to-produce-diagnostic)

**Found.** An ambiguous call (`make(1)`, with one plain generic overload and one parameter-pack overload) is the argument of a second ambiguous overloaded call (`check`, with `some P` and `some Q` overloads). The source is ill-formed on purpose. The type checker does not report an ambiguity. It emits the fallback error "failed to produce diagnostic for expression" instead. The folder counts an "ambiguous use of" error as the fix.

**Where it fires.** The folder says the bug fires on every toolchain it tested, from 6.3.3 through 6.5-dev. The test expects it everywhere (`when: { true }`). In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS, Windows) passed, so the trigger ran and the bug fired on each of them.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` fails in the constraint solver's diagnostic phase of the type checker, which finds no fix to report for the nested ambiguity.

### Upstream action

New issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: no
requires: failed to produce diagnostic
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
Posted by `issue-check 24 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift "failed to produce diagnostic" ambiguous`: #88540 open [6.3] "Failed to produce diagnostic for expression" regression; #56472 open [SR-14083] Failed to produce diagnostic on misusing PinnedScrollableViews; #92385 open Failed to produce diagnostic when tuple-destructuring a generic result inferred from a Void closure; #72533 open failed to produce diagnostic for ... a range expression; #88533 open Failed to produce diagnostic when bare View is mixed with ToolbarItem inside `.toolbar { }`; #61039 open SwiftUI: Failed to produce diagnostic for expression when using keyword 'open' in some contexts; #57896 open [SR-15593] Failed to produce diagnostic for expression;  case let in Swift UI view; #88496 open Compiler fails to produce diagnostic for `if case .X(.Y) = Z`
- `gh search prs --repo swiftlang/swift "failed to produce diagnostic" ambiguous`: #92376 open [Sema] Diagnose nested generic operator argument mismatch; #88641 open Diagnose overloaded function ref ambiguity in argument position; #80042 open [Sema] Produce expected diagnostic for invalid operator usage in loop; #89852 open [Sema] Pre-check capture list bindings inside macro expansion buffers; #91561 closed fix: improve diagnostic for heterogeneous collection literals; #85591 merged [Diagnostics] Increase impact for missed property diagnostic; #71701 merged [CSDiagnostics] Add diagnostics for holes in generic parameter packs; #40655 merged [5.6][Diagnostics] Fixes for a couple of "failed to produce diagnostic" issues related to ambiguities

Verdict: no exact duplicate. #88540, #92385 and #72533 report the same fallback diagnostic for other expressions (no nested ambiguous overload with a parameter pack). New issue.

### Minimal reproduction

```swift
func make<T>(_: T) -> Int { 0 }
func make<each T>(_: (repeat each T)) -> Int { 0 }
func check(_: some Equatable) {}
func check(_: some CustomStringConvertible) {}
check(make(1))
```

```sh
swiftc -typecheck repro.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 --require 'failed to produce diagnostic' -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 178 → 172 bytes (5 lines) in 4 steps, 46 runs, 2 passes (last pass kept nothing: fixed point), 4 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient (only function bodies, which makes the file a different program, so the hand-reduced file is kept).

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. Removing either `make` overload or either `check` overload gives the right ambiguity error, so no ingredient could be removed. It found only respellings: `some` as plain generic parameters and `Sendable` in place of `CustomStringConvertible` fail the same way. All claims in the draft held.

### Upstream draft

**Title:** "failed to produce diagnostic for expression" for an ambiguous pack overload passed to an ambiguous `some P` overload

### Description
An ambiguous call (`make(1)`, with a plain generic overload and a parameter-pack overload that takes a tuple of the pack) is the argument of a second ambiguous call (`check`, with `some Equatable` and `some CustomStringConvertible` overloads). The code is ill-formed. The type checker should report an ambiguity, but it emits the fallback error "failed to produce diagnostic for expression".

Actual result:
```
repro.swift:5:1: error: failed to produce diagnostic for expression; please submit a bug report (https://swift.org/contributing/#reporting-bugs)
5 | check(make(1))
  | `- error: failed to produce diagnostic for expression; please submit a bug report (https://swift.org/contributing/#reporting-bugs)
```

No assertion fires.

### Reproduction
```swift
func make<T>(_: T) -> Int { 0 }
func make<each T>(_: (repeat each T)) -> Int { 0 }
func check(_: some Equatable) {}
func check(_: some CustomStringConvertible) {}
check(make(1))
```

```sh
swiftc -typecheck repro.swift
```

### Expected behavior
An error that names the ambiguity, for example `ambiguous use of 'check'` or `ambiguous use of 'make'`.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```
macOS 27.2, arm64.

### Additional information
What the failure needs:
- With a variadic overload `make<T>(_: T...)` in place of the pack overload, the correct error comes: `ambiguous use of 'check'`.
- With a pack overload without the parentheses (`_: repeat each T`), the correct error comes: `ambiguous use of 'check'`.
- With two protocols where one refines the other (`Equatable` and `Hashable`, or `Equatable` and `Comparable`), the correct error comes: `ambiguous use of 'make'`.
- With `any Equatable` in place of `some Equatable`, the correct error comes: `ambiguous use of 'make'`.
- `check(make(()))` fails the same way as `check(make(1))`.
- Language mode does not matter (Swift 5 and Swift 6 both fail).

Toolchains checked earlier (Ubuntu 24.04 x86_64, 3 December 2026):
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: fails with the error above.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: fails the same way.
- Swift 6.3.3 to 6.4.x on macOS arm64 and Windows: fails (seen on an equivalent form with two local protocols).

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95770 on 2026-12-21.

Approved by Coen: 2026-12-21 ("file all nine after final check they meet the toolchain-issue criteria as well as the swiftlang criteria to file. Make sure there is no duplicate issue already filed.")

