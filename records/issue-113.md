# Record of issue #113: Type checker: no concrete type satisfies a same-element requirement (SameElementRequirements)

The full text of the issue before it was cut to what is wanted, found, decided and done (20 December 2026 sweep of long issues).

A same-element requirement such as `repeat each T == U` can be declared behind the experimental flag `SameElementRequirements`, but no concrete type satisfies it. SE-0393 accepted these requirements in 2023. They are the first of two things that block a flat choice over a parameter pack in coder and http-router; noncopyable packs are the second.

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

- The compiler rejects valid code. SE-0393 (Value and Type Parameter Packs) defines a same-type requirement between a pack and a scalar type as "a same-element requirement". Observed: the text of the proposal.
- Inferred from the source at main, not confirmed with a patched compiler: `Requirement::checkRequirement` in `lib/AST/Requirement.cpp` expands a `PackType` into its elements for conformance, layout and superclass requirements. The case `RequirementKind::SameType` only calls `firstType->isEqual(getSecondType())`, so it compares the whole pack with the scalar type.

### Upstream action

Comment on an existing open issue

The issue is `swiftlang/swift` 74979, "Same-element requirements are not yet supported", open and without an assignee on 2026-12-17.

### Crash signature

```
crashed: no
requires: requires the types 'Swift.Int' and 'Swift.Int' be equivalent
```

### Toolchain matrix

macOS 27.2.1 arm64, toolchains from swift.org, run 2026-12-17 with the minimal reproduction.

| Toolchain | Result |
|---|---|
| 6.4.4 | the flag is refused: "experimental feature 'SameElementRequirements' cannot be enabled in production compiler" |
| 6.4.x-snapshot-2026-12-04 | reproduces |
| 6.5.x-snapshot-2026-12-11 | reproduces |
| main-snapshot-2026-12-01 | reproduces |
| main-snapshot-2026-12-11 | reproduces |

Without the flag, 6.4.4 reports "same-element requirements are not yet supported".

### Regression range

Not a regression: the feature was never finished. It was implemented in the requirement machine (`swiftlang/swift` pull requests 67465 and 70227) and put behind the flag in September 2023.

### Duplicate search

Searched swiftlang/swift on 2026-12-17, issues and pull requests, open and closed: `same-element requirements are not yet supported`; `same-element requirement`; `same element pack`; `repeat each same-type requirement`; `SameElementRequirements` in the code.

- 74979: open, the same missing feature. A comment there reduces it to an extension of a concrete type; it does not show that the flag's own requirement cannot be satisfied.
- 79875: closed, the flag together with opaque return types.

Verdict: comment on 74979, no new issue.

### Minimal reproduction

```swift
struct S<U, each T> where repeat each T == U {}
_ = S<Int, Int>.self
```

```sh
swiftc -typecheck -enable-experimental-feature SameElementRequirements repro.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a choice over a pack, `struct Choice<I, each C: P> where repeat (each C).I == I`, used as `Choice<Int, A, B>`.
- By hand: the protocol, the associated type and the stored tuple removed; one element in place of two.
- A/B on main-snapshot-2026-12-11 (observed):
  - the declaration alone: compiles
  - `repeat each T: Equatable` or `repeat each T: AnyObject` in place of the same-type requirement: compiles, also with two elements
  - an empty pack, `S<Int>`: "requires the types 'Int' and '' be equivalent"
  - two elements, `S<Int, Int, Int>`: "requires the types 'Int' and 'Int, Int' be equivalent"
  - a wrong element, `S<Int, Int, String>`: rejected with the same kind of message, as it should be rejected
  - an associated type, `repeat (each T).Element == U` with `S<Int, [Int], Set<Int>>`: fails in the same way
- Found beside it, not part of the reproduction:
  - a concrete type on the scalar side, `repeat (each C).I == Int`: "same-type requirements between packs and concrete types are not yet supported"
  - in a function, `func f<U, each T>(_: U, _: repeat each T) where repeat each T == U {}`: "parameter of non-'Copyable' type 'repeat each T' must specify ownership", although nothing there is noncopyable

### Upstream draft

Comment on `swiftlang/swift` 74979:

With `-enable-experimental-feature SameElementRequirements`, a same-element requirement can be declared, but no concrete type satisfies it:

```swift
struct S<U, each T> where repeat each T == U {}
_ = S<Int, Int>.self
```

```sh
swiftc -typecheck -enable-experimental-feature SameElementRequirements repro.swift
```

```
repro.swift:2:5: error: 'S' requires the types 'Swift.Int' and 'Swift.Int' be equivalent
```

With two elements, `S<Int, Int, Int>`, the message is "requires the types 'Int' and 'Int, Int' be equivalent". It is the same for an associated type (`repeat (each T).Element == U`). A conformance requirement in the same place (`repeat each T: Equatable`) works.

The cause seems to be in `Requirement::checkRequirement` (`lib/AST/Requirement.cpp`). For conformance, layout and superclass requirements it expands a `PackType` and checks each element. The case `RequirementKind::SameType` only compares the two types with `isEqual`, so it compares the whole pack with the scalar type. I read this in the source and have not tested a fix.

Seen on the main snapshot of 2026-12-11 (macOS arm64), and on the 6.5.x snapshot of 2026-12-11 and the 6.4.x snapshot of 2026-12-04.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [ ] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

_No response_

### Compiler trial, 25 December 2026

The compiler was built from `swiftlang/swift` main 6228f6664b2322eb531f7f50b416650618600585 with `llvm-project` 4d92bf1d64f1820138e6faf94397b4ced88e1488 (Linux x86_64, release with assertions), once without and once with [issue-113-same-element.patch](issue-113-same-element.patch). Everything in this section was observed on those two builds, unless it says inferred. Nothing was posted upstream.

**The cause named above is right, but incomplete.** The requirement reaches `Requirement::checkRequirement` as `U == each T`, with the pack on the second side. To expand only a pack on the first side, as the other kinds do, would not have fixed the minimal reproduction. The patch expands a pack on either side when the other side is not a pack.

| Case | Without the patch | With the patch |
|---|---|---|
| `S<Int, Int>`, the minimal reproduction | refused | compiles |
| `S<Int, Int, Int>`, two elements | refused | compiles |
| `S<Int>`, an empty pack | refused | compiles |
| `(each T).Element == U` with `S<Int, [Int], Set<Int>>` | refused | compiles |
| `S<Int, String>`, `S<Int, Int, String>`, `S<Int, String, Int>` | refused | refused; the message now names the wrong element: "requires the types 'String' and 'Int' be equivalent" |
| `(each T).Element == U` with `S<Int, [Int], Set<String>>` | refused | refused |

**What the patch does not fix.** Each of these fails with and without it, except the last, which could not be reached before:

1. An expression that makes the constraint solver check the requirement: an initializer call such as `Choice<Int, A, B>(options: (A(), B()))`, or a generic call that needs a conditional conformance `extension S: Q where repeat each T == U`. `ConstraintSystem::addConstraint` turns the requirement into one `Bind` between the pack and the scalar. A fix probably needs a constraint that waits until the pack is known (inferred).
2. Forwarding in a generic context: `S<V, repeat each E>` where `repeat each E == V` already holds is refused with "requires the types 'each E' and 'V' be equivalent".
3. The runtime. A program that prints `S<Int, Int, Int>.self` compiles and then crashes: "failed type lookup for main.S<Swift.Int, Pack{Swift.Int, Swift.Int}>: Cannot demangle a free-standing pack". The same program without the requirement, or with `repeat each T: Equatable`, runs. The compiler emits the scalar as the subject of the requirement (`lib/IRGen/GenMeta.cpp`), and the check in `stdlib/public/runtime/ProtocolConformance.cpp` compares a type with a type or a pack with a pack, never a type with a pack. A fix in the runtime would not reach systems that already ship an older one (inferred).

So the patch is a correct first part, not the feature: a flat choice over a pack in coder and http-router stays blocked.

**The compiler's own tests, with the patch.** Everything under `test` except `Unit`, `SourceKit` and `benchmark`, and under `validation-test` the folders `Sema`, `SIL`, `SILGen`, `NameBinding`, `Parse`, `IRGen`, `crashers` and `crashers_fixed`: 23,842 tests, of which 19,954 passed, 73 failed as expected, 3,784 are not supported on this platform and 31 failed. The same 31 fail on the build without the patch. The C++ unit tests, the SourceKit tests and the other validation tests did not run. The patch adds one test, `test/Generics/parameter-pack-same-element-concrete-arguments.swift`: it passes with the patch and fails without it.

**The upstream draft above needs a change before it can be posted.** Its last two sentences about the cause ("so it compares the whole pack with the scalar type. I read this in the source and have not tested a fix.") should say that a fix was tested, that the pack can be on either side, and that the solver and the runtime need work too. Posting still needs Coen's yes.

## Whether to report it (1 January 2027)

Not a new report. The fault is known upstream as swiftlang/swift#74979 (open on 17 December 2026), and the record holds a comment draft for it. SameElementRequirements is an experimental feature.
