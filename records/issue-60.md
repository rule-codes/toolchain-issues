# Record of issue #60: Member type of a generic type alias used without arguments is not found (`A.M`)

## Text of the issue before it was cut (1 January 2027)

Reproducer: [`swift-issue-unbound-generic-typealias-member-lookup`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-unbound-generic-typealias-member-lookup)

**Found.** `Carrier<Substrate>` declares `typealias Member = P` in an extension, and `typealias Alias<T> = Carrier<[T]>` is a generic alias of it. `extension Alias.Member { }` fails: "'Member' is not a member type of type 'Alias'". The same lookup is accepted through the unbound generic type itself (`Carrier.Member`), through the bound alias (`Alias<Int>.Member`), and through a non-generic alias to the unbound generic type (`Bare.Member`, with `typealias Bare = Carrier`). So the rejection is specific to a generic alias used without arguments. The folder says this reproduces the same way on 6.3.3, Apple Swift 6.4 (swiftlang-6.4.0.27.1), a 6.4.x nightly and a main nightly; it is not a regression, and no toolchain is known to accept it.

**Where it fires.** The test expects the bug on every platform (`when: { true }`). The harness counts the bug as fired when the compiler output contains "is not a member type of type" and "Alias". In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS and Windows) passed, so the trigger ran on each of them and the rejection appeared, the main snapshot included.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

#### Owner

swiftlang/swift

#### Why this owner

`swiftc -typecheck` rejects valid code during member-type lookup in the type checker.

#### Minimal reproduction

`Sources/reproducer.swift`, with its header comment shortened (it pointed to records that no longer exist). The folder also has `Sources/Reproducer/main.swift`, a standalone probe that runs the same command; the test does not run it.

```swift
// Member-type lookup does not look through an UNBOUND GENERIC typealias,
// though it does through the unbound generic NOMINAL type the alias refers
// to (row 1), the BOUND form of the same alias (row 2), and a NON-generic
// alias to an unbound generic NOMINAL (row 5). This file fails
// `swiftc -typecheck` by design (row 4).

public struct Carrier<Substrate> {}

public protocol P {}

extension Carrier {
    public typealias Member = P
}

public typealias Alias<T> = Carrier<[T]>

public typealias Bare = Carrier

// Row 1 — OK: unbound generic NOMINAL base.
extension Carrier.Member { func viaNominal() {} }

// Row 2 — OK: bound generic ALIAS base.
extension Alias<Int>.Member { func viaBoundAlias() {} }

// Row 4 — error: 'Member' is not a member type of type 'Alias'.
// THE BUG: unbound generic ALIAS base.
extension Alias.Member { func viaUnboundAlias() {} }

// Row 5 — OK: NON-generic alias to an UNBOUND GENERIC NOMINAL base.
extension Bare.Member { func viaNonGenericAliasToUnboundNominal() {} }
```

```sh
swiftc -typecheck -swift-version 6 Sources/reproducer.swift
```

## Report

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

The type checker of `swift-frontend` fails a member-type lookup. One file, no import, from the command line.

### Upstream action

New issue

### Crash signature

```
crashed: no
requires: is not a member type of type
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

Ubuntu 24.04 x86_64, run 2027-01-01 with the reproduction below (6.5.x and main are assertion builds, 6.4.4 is not).

### Regression range

Not known: no older release was run.

### Duplicate search

Searched swiftlang/swift on 2027-01-01, open and closed, issues and pull requests, with `gh api -X GET search/issues` and `is:issue` or `is:pr`: word searches, the equivalent of

- `gh search issues <terms> --repo swiftlang/swift`
- `gh search prs <terms> --repo swiftlang/swift`

Terms: `unbound generic typealias is not a member type extension`.

Read by title only: swiftlang/swift#43248, #33763, #39652, #18831, #1297. None is a member type through a generic alias.

Verdict: no duplicate found. File a new issue.

### Minimal reproduction

```swift
struct C { struct M {} }
typealias A<T> = C
extension A.M {}
```

```sh
swiftc -typecheck r.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a generic `Carrier` with a protocol typealias and an alias `Carrier<[T]>` (the folder's reproducer).
- `issue-reduce` (`--require "is not a member type"`) reached a fixed point by deleting the declaration of the generic type, which leaves an undefined name; not adopted.
- By hand and in review: the array, the generic parameter of the outer type and the protocol removed.
- Independent review: reproduced on main-snapshot-2026-12-11 from the draft alone, on Linux x86_64, 2027-01-01. Three rounds; in the third no ingredient could be removed. Its wider title is adopted.

### Upstream draft

**Title:** Member type of a generic type alias used without arguments is not found (`A.M`)

### Description
`C.M` can be extended, but not through a generic alias `typealias A<T> = C`: `extension A.M {}` says that `M` is not a member type of `A`.

### Reproduction
```swift
struct C { struct M {} }
typealias A<T> = C
extension A.M {}
```

```sh
swiftc -typecheck r.swift
```

The output is

```
r.swift:3:13: error: 'M' is not a member type of type 'r.A'
```

### Expected behavior
`extension A.M {}` is accepted as `extension C.M {}` is, or the diagnostic says why not.

### Environment
```
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: x86_64-unknown-linux-gnu
Build config: +assertions
```
Ubuntu 24.04, x86_64. This is the main snapshot of 2026-12-11.

### Additional information
- The same on the 6.5.x snapshot of 2026-12-11 and on Swift 6.4.4.
- `extension C.M {}` and `extension A {}` compile, and so does `extension A<Int>.M {}`.
- It fails the same way when `C` is generic (`typealias A<T> = C<T>`).
- The error is not specific to extensions: `func f(_: A.M) {}` gets it too.

An AI agent drafted this report.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed. A filing needs Coen's explicit yes.
