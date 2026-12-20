# Record of issue #112: Runtime: a nested conditional Copyable conformance is checked in time 2^depth

The full text of the issue before it was cut to what is wanted, found, decided and done (20 December 2026 sweep of long issues).

Reproducer: [`swift-issue-runtime-nested-conditional-copyable-exponential-check/`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-runtime-nested-conditional-copyable-exponential-check)

The Swift runtime checks a conditional `Copyable` conformance of a nested generic type in time about 2^depth. Depth 20 takes about 0.56 s, depth 22 about 2.3 s.

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

- The time is spent in the Swift runtime (libswiftCore), not in our code or a package. Observed: a stack sample of the program at depth 28 on main-snapshot-2026-12-11 (`swiftc -Onone -g`, then `lldb -p <pid> --batch -o "bt 16"`) shows `swift_getTypeByMangledNode` ← `swift_getTypeByMangledName` ← `resolveTypeForRequirementCheck` ← `swift::_checkGenericRequirements` ← `swift::checkInvertibleRequirements` ← `swift::_checkGenericRequirements` …, one pair per level, all in `libswiftCore.so`.
- It reproduces with open-source toolchains from swift.org on Linux, with a single file that uses only the standard library. Observed: the matrix below.
- The runtime is in swiftlang/swift, so the owner is swiftlang/swift. Inferred from the routing table of UPSTREAM-PROCEDURE.md (a runtime defect).
- The code is valid: SE-0427 (Noncopyable generics) allows `extension One: Copyable where P: Copyable` for a type with a `~Copyable` parameter, and the program compiles without a diagnostic. Observed: `swiftc -typecheck repro.swift` on 6.4.4 prints nothing.

### Upstream action

New issue

### Crash signature

```
crashed: no
requires: slow: true
```

Not a crash: the program prints `slow: true` when the check of a type nested 20 deep takes more than 100 ms. Taken with `issue-reduce repro.swift --signature --require "slow: true" -- swiftly run swift {} +6.4.4`.

### Toolchain matrix

The 2-line reproduction, on macOS 27.2.1 arm64, run 2026-12-17. Each program was compiled with the toolchain's `swiftc` and run with `DYLD_LIBRARY_PATH` set to that toolchain's `usr/lib/swift/macosx`; `DYLD_PRINT_LIBRARIES` showed that it loaded that toolchain's `libswiftCore`.

| Toolchain | Result |
|---|---|
| 6.4.4 | reproduces |
| 6.4.x-snapshot-2026-12-04 | reproduces |
| 6.5.x-snapshot-2026-12-11 | reproduces |
| main-snapshot-2026-12-11 | reproduces |
| 6.3.1 | reproduces |
| 6.0.3 | reproduces |

On Linux x86_64 the 2-line reproduction was run on 6.4.4 and main-snapshot-2026-12-11 only, and reproduces on both ([review](https://github.com/rule-codes/toolchain-issues/issues/112#issuecomment-7801966164)). The table below is for the earlier 4-line reproduction, which declares its own type `One`.

Linux x86_64, Ubuntu 24.04, toolchains from download.swift.org; `issue-check --body-file <this record> --matrix 6.4.4,6.4.x-snapshot-2026-12-04,6.5.x-snapshot-2026-12-11,main-snapshot-2026-12-11,6.3.1,6.0.3`, run 2026-12-17 with the 4-line reproduction.

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
| 6.4.x-snapshot-2026-12-04 | Swift version 6.4.4-dev (LLVM ad5c4aa04712db9, Swift 404910cc822d57a) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.3.1 | Swift version 6.3.1 (swift-6.3.1-RELEASE) | reproduces |
| 6.0.3 | Swift version 6.0.3 (swift-6.0.3-RELEASE) | reproduces |

macOS: the folder's test runs in this repository's CI on macOS on each push that changes it; see the CI of 127dccd and later.

### Regression range

Not a regression: it reproduces on 6.0.3, the first release with noncopyable generics, and on every later toolchain tested (matrix above).

### Duplicate search

Searched swiftlang/swift on 2026-12-17, issues and pull requests, open and closed. The `gh` porcelain is refused in this environment, so each query ran as the REST search `gh api -X GET search/issues -f q='repo:swiftlang/swift is:issue <terms>'` (and `is:pr`), the equivalent of:

- `gh search issues "<terms>" --repo swiftlang/swift --state all`
- `gh search prs "<terms>" --repo swiftlang/swift --state all`

Terms: `checkInvertibleRequirements`; `checkGenericRequirements`; `_checkGenericRequirements exponential`; `Copyable conditional conformance slow`; `swift_getTypeByMangledName exponential`; `swift_getTypeByMangledName slow nested`; `getTypeByMangledName performance`; `nested generic type metadata exponential`; `exponential time metadata`; `exponential demangle`; `conditional Copyable runtime performance`; `invertible requirements runtime slow`; `invertible protocol conformance runtime`; `noncopyable nested generic hang`; `Copyable runtime check nested`.

Hits read and set aside: #81155 (keypath demangle crash in a variadic generic function), #56725, #52013, #92887, #95174 (crashes in requirement checking, not time), #74267 / #74357 (key-argument indexing in invertible checks: a correctness fix, merged in 2024; 6.0.3 has it and still reproduces), #74604 (IRGen encoding of conditional Copyable requirements), #52431 (allocation count of a cast). Pull request 90558 reduces the stack space of recursive conformance checks for deeply nested types, not their time; 6.4.4 and main contain it and still reproduce. None is about time that grows with nesting depth.

Verdict: no duplicate, open or closed. File a new issue.

### Minimal reproduction

```swift
let time = ContinuousClock().measure { print([Int????????????????????].self) }
print("slow:", time > .milliseconds(100))
```

```sh
swift repro.swift
```

### Reproduces on

6.4.4

### Reduction record

- Start: the original issue text's reproduction, `[One<One<…<L>…>>].self` with a struct `L`, measured by depth.
- By hand: the chain of 20 type aliases, then the two nested aliases, then the inline type (review rounds below); `Int` for `L`, then `()` for `Int`; a bound of 100 ms in place of a ratio of two times, because a ratio of two tiny times let the reducer keep a program without the bug (`measure { }` against `measure { print() }`).
- The verdict prints `slow: true`, a text that no line of the source holds, so a compile error that echoes the source cannot match. An earlier verdict word `exponential` did match such an error; it was replaced.
- `issue-reduce repro.swift --require "slow: true" --jobs 2 -o reduced.swift -- swiftly run swift {} +6.4.4` on the final file: `Reduced 273 → 273 bytes (4 lines) in 1 steps, 31 runs, 2 passes (last pass kept nothing: fixed point)`; signature still matches. An earlier run removed `: ~Copyable` from `One` and the time argument of the last `print`; both removals were kept.
- A/B on 6.4.4 for each ingredient left (observed, `swift <file>`):
  - no `~Copyable` on `P` (`struct One<P> {}`, same extension): `slow: false`
  - no extension: `slow: false`; `extension One: Copyable {}`: does not compile; `where P: ~Copyable`: `slow: false`
  - no Array (`print(One<…>.self)`) or Optional in its place (`(One<…>)?.self`): `slow: false`
  - no `print` (`_ = [One<…>].self`, also `as Any.Type`): `slow: false`
  - depth 18: 0.14 s, too close to the bound; depth 20 kept
  - the same type passed to `func f<T>(_: T.Type) { print([T].self) }`: `slow: false`
  - `struct One<P: ~Copyable>: ~Copyable {}` with the extension: `slow: true`; `swiftc -O` and `swiftc -Onone`: `slow: true`
- Independent review, round 1 (a fresh agent with only the draft, in an empty directory): reproduced on 6.4.4 and main-snapshot-2026-12-11; removed no ingredient; a shorter spelling (two nested aliases) adopted.
- Independent review, round 2 (a new fresh agent with only the new draft): reproduced on 6.4.4 and main-snapshot-2026-12-11; removed the two type aliases (an ingredient); corrected the 30-level estimate (about ten minutes, not hours) and the explanation (one recheck per level would be quadratic). Adopted; matrix re-run.
- Independent review, round 3 (a new fresh agent with only the new draft): Independent review: reproduced on 6.4.4 and main-snapshot-2026-12-11 from the draft alone; no ingredient could be removed, each with its A/B result above; `()` for `Int` adopted as a shorter respelling, which needs no further round. Matrix re-run on the final file.

- Validation after round 3 ([comment](https://github.com/rule-codes/toolchain-issues/issues/112#issuecomment-7801711200)): both declarations removed, because `Optional` has the same conditional conformance. The entries above are about the 4-line version. A/B for the 2-line version on 6.4.4 and main-snapshot-2026-12-11, macOS arm64: no array, `slow: false`; no `print`, `slow: false`; 20 nested arrays in place of the optionals, `slow: false`; `-O` and `-Onone`, `slow: true`.
- Independent review, round 4 ([comment](https://github.com/rule-codes/toolchain-issues/issues/112#issuecomment-7801966164)), from the new draft alone: reproduced on Linux x86_64 with 6.4.4 and main-snapshot-2026-12-11; no ingredient could be removed; the explanation agrees with the source. Its two text corrections (Linux, other triggers) are adopted; the reproduction is unchanged.

### Upstream draft

Title: Runtime checks a conditional Copyable conformance of a nested generic type in time 2^depth

#### Description

The runtime takes time exponential in the nesting depth to check a conditional `Copyable` conformance of a nested generic type: about 2^depth. Each level of nesting about doubles the time. Nested `Optional` shows it, and so do nested `Result` and `InlineArray`.

The check runs when a mangled name that holds the nested type in a position that must be `Copyable` is demangled to produce a metatype value, such as the element of an `Array` (`Element: Copyable`) in `print([T].self)`. A bare `_ = [T].self` does not trigger it, and neither does `print(T.self)`. `print` is not the cause: `print(Set<T>.self)` is slow too, and so is `ObjectIdentifier([T].self)` without `print`.

The doubling comes from `_checkGenericRequirements` in `stdlib/public/runtime/ProtocolConformance.cpp`. To check the conditional conformance of one level, `checkInvertibleRequirements` calls `_checkGenericRequirements`, which calls `checkInvertibleRequirements` on the type argument twice:

1. for the written requirement `P: Copyable`, which IRGen encodes as an `InvertedProtocols` requirement with the index `0xFFFF`;
2. in the loop at the end, which checks every generic argument for all invertible protocols that are not suppressed.

Each of the two calls checks all the levels below again. With a breakpoint on `checkInvertibleRequirements` in the 6.4.4 runtime, and the type `One` below, the two call sites are hit equally often from inside another such check: 40, 56, 88 and 152 times each at depths 3, 4, 5 and 6. The increase doubles with each level.

A type declared in a program is affected in the same way when it has a `~Copyable` parameter and a conditional `Copyable` conformance:

```swift
struct One<P: ~Copyable> {}
extension One: Copyable where P: Copyable {}
```

So a result builder that nests such a type one level per element, for example an `Either<A: ~Copyable, B: ~Copyable>` that is `Copyable` where `A` and `B` are, takes exponential time when its type is demangled in such a position. A generic type without a `~Copyable` parameter is not affected.

#### Reproduction

```swift
let time = ContinuousClock().measure { print([Int????????????????????].self) }
print("slow:", time > .milliseconds(100))
```

```sh
swift repro.swift
```

The program prints the type, then `slow: true` when the check of `Int` in 20 nested optionals takes more than 100 ms. On Swift 6.4.4 (macOS arm64, Apple M3) it takes about 1.1 s.

Time for `print([T].self)` by depth, where `T` is `Int` in that many nested optionals, on macOS arm64 (Apple M3), compiled with `swiftc` and run with the runtime of the toolchain:

| Depth | Seconds, 6.4.4 | Seconds, main snapshot 2026-12-11 |
|---|---|---|
| 14 | 0.018 | 0.019 |
| 16 | 0.070 | 0.069 |
| 18 | 0.28 | 0.30 |
| 20 | 1.13 | 1.19 |
| 22 | 4.58 | 4.72 |

#### Expected behavior

The check takes time linear in the depth, and the program prints `slow: false`.

#### Environment

Reproduces on macOS 27.2.1 arm64 with Swift 6.4.4 release, the 6.4.x snapshot of 2026-12-04, the 6.5.x snapshot of 2026-12-11 and the main snapshot of 2026-12-11 (`Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)`), each with its own runtime. Also on Swift 6.0.3 and 6.3.1, so it is not a regression. The same at `-Onone` and `-O` when compiled with `swiftc`.

Also on Linux x86_64 with Swift 6.4.4 release and the main snapshot of 2026-12-11. On Linux x86_64 (Ubuntu 24.04) all six toolchains reproduce it with the type `One` above nested 20 deep in place of the optionals.

#### Additional information

Passing the nested type to a generic function and printing `[T].self` there does not trigger it (`func f<T>(_: T.Type) { print([T].self) }`, called with `One` nested 20 deep, takes about 1 ms): there the conformance comes from the caller, and the runtime does not check it.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95605 on 2026-12-17, exactly as drafted.

Approved by Coen: 2026-12-17 ("Check and file")


---
_Generated by [Claude Code](https://claude.ai/code)_


