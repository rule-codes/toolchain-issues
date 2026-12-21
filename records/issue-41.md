# Record of issue #41: SILGen crashes when a tuple of a pack expansion is passed on to another pack-generic function

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-silgen-pack-expansion-tuple-argument`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-silgen-pack-expansion-tuple-argument)

**Found.** A function `g<each T>` takes a parameter of type `(repeat each T)` and passes it straight on to another function `f<each T>` with the same parameter type. Compiling this crashes the compiler in SILGen. The harness recognizes the crash by `can't extract elements from tuples containing pack expansions`, `While silgen emitApplyExpr` or `While silgen visitDecl 'g(_:)'` in the output. The folder says a release build of the compiler sometimes hangs on this code instead of crashing.

**Where it fires.** The folder gives no toolchain versions for the crash. The test expects the bug on every platform (`when: { true }`). It counts a crash with one of the markers as the bug, and it also counts a compile that runs past its 600-second limit as the bug, because of the hang. On all four CI legs (Linux release, Linux nightly, macOS and Windows) the test passed, so on each leg the compiler crashed or hung; the CI result does not say which.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

The Swift frontend crashes in SILGen while it emits the call `f(t)` inside `g(_:)`.

### Upstream action

Comment on an existing open issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: yes
assertion: (!tupleTy.containsPackExpansionType() && "can't extract elements from tuples containing pack expansions " "right now")
phase: While silgen emitApplyExpr expression
frame 0: swift::Lowering::RValue::copy
frame 1: swift::Lowering::RValue::extractElements
frame 2: swift::Lowering::ArgumentSourceExpansion::ArgumentSourceExpansion
frame 3: ArgEmitter::emit
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces (asserts: (!tupleTy.containsPackExpansionType() && "can't extract elements from tuples containing pack expansions " "right now")) |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces (asserts: (!tupleTy.containsPackExpansionType() && "can't extract elements from tuples containing pack expansions " "right now")) |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | different crash |
Posted by `issue-check 41 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64. 6.4.4 is a release toolchain without assertions.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift pack expansion tuple SILGen`: #95223 open `_read` accessor that yields a pack expansion tuple crashes SILGen; #95222 open Assigning an element of a tuple that contains a pack expansion crashes SILGen; #86348 open SILGen crash in emitPackExpansionIntoPack when calling cross-module function with pack expansion argument; #94694 open Asserts compiler: "Non-trivial type with BitwiseCopyable conformance!?" for a library-evolution BitwiseCopyable struct in a generic (Bool, T) result, e.g. Set.insert; #72432 open Compiler crashes when using inlined tuple pack expansion as associated value of an enum; #66392 open Assertion failed: (!tupleTy.containsPackExpansionType() && "can't extract elements from tuples containing pack expansions " "right now"), function extractElements, file RValue.cpp; #69028 open Parameter packs for functions with arbitrary parameters causes compiler crash when passed a function with more than zero parameters; #74207 open Compiler crash with calling block with parameter pack
- `gh search prs --repo swiftlang/swift pack expansion tuple SILGen`: #95202 open [SILGen] Lower stored pack expansion tuples with the base substitutions; #95209 open [SILGen] Match tuple element l-values with pack expansion patterns; #95428 open [SILGen] Expand stored tuple arguments containing packs; #89113 open Add 24 parameter-pack regression tests (bundle); #95483 closed [6.5] [lifedep] LocalVariableUtils: handle partial-assignment from the move-checker; #89100 closed [release/6.3] Add regression test: pack expansion multi tuple concurrent (runtime dealloc bug); #89102 closed [release/6.3] Add regression test: pack expansion tuple to closure (compiler crash); #89101 closed [release/6.3] Add regression test: pack expansion multi tuple (compiler crash)

Verdict: #66392 (open, reopened) has the same extractElements assertion for tuples that contain a pack expansion; open PRs #95202, #95209 and #95428 work on stored pack-expansion tuples but none names this call shape. Comment on swiftlang/swift#66392.

### Minimal reproduction

```swift
func f<each T>(_ t: (repeat each T)) {}
func g<each T>(_ t: (repeat each T)) { f(t) }
```

```sh
swiftc -emit-silgen repro.swift -o /dev/null
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 86 → 86 bytes (2 lines) in 2 steps, 31 runs, 2 passes (last pass kept nothing: fixed point), 4 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient, so that file is kept.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove. All tested claims held.

### Upstream draft

**Title:** Forwarding a `(repeat each T)` tuple parameter to another function crashes SILGen ("can't extract elements from tuples containing pack expansions")

### Summary
This is a second, smaller way to reach the assertion in this issue. A function whose parameter is a tuple of a pack expansion, `(repeat each T)`, passes that parameter straight on to another function with the same parameter type. SILGen crashes while it emits the call. No stored property and no wrapper type are needed, and no compiler flags are needed.

### Reproduction
```swift
func f<each T>(_ t: (repeat each T)) {}
func g<each T>(_ t: (repeat each T)) { f(t) }
```

```sh
swiftc -emit-silgen repro.swift -o /dev/null
```

### Expected result
The file compiles. `g` passes its tuple to `f` unchanged.

### Actual result
```
RValue.cpp:704: void swift::Lowering::RValue::extractElements(SmallVectorImpl<RValue> &) &&: Assertion `!tupleTy.containsPackExpansionType() && "can't extract elements from tuples containing pack expansions " "right now"' failed.
4.	While silgen visitDecl 'g(_:)' (at repro.swift:2:1)
6.	While silgen emitApplyExpr expression at [repro.swift:2:40 - line:2:43] RangeText="f(t"
#11 swift::Lowering::RValue::extractElements(llvm::SmallVectorImpl<swift::Lowering::RValue>&) &&
#12 swift::Lowering::ArgumentSourceExpansion::ArgumentSourceExpansion(swift::Lowering::SILGenFunction&, swift::Lowering::ArgumentSource&&, bool)
#13 (anonymous namespace)::ArgEmitter::emit(swift::Lowering::ArgumentSource&&, swift::Lowering::AbstractionPattern, bool, std::optional<swift::AnyFunctionType::Param>)
#14 (anonymous namespace)::ArgEmitter::emitSingleArg(...)
```

### What it needs
- The parameter of `g` is the tuple `(repeat each T)`. If `g` takes the pack directly and builds the tuple at the call (`func g<each T>(_ t: repeat each T) { f((repeat each t)) }`), it compiles on both toolchains below.
- A compiler without assertions does not stop at the assertion; it crashes later with a segmentation fault (see Toolchain).

### Toolchain
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: fails with the assertion above.
- swift-6.4.3-RELEASE, Ubuntu x86_64: segmentation fault in SILGen (`While silgen visitDecl 'g(_:)'`); top frames `GenericEnvironment::forEachPackElementBinding`, `OpenPackElementInst::create`, `SILGenFunction::emitDynamicPackLoop`.
- Swift 6.4.3 (assertions) on Windows, Apple Swift 6.4.2 on macOS: the compiler crashed or hung (an earlier observation says a release compiler sometimes hangs on this code instead of crashing; not seen on the two Linux toolchains above).

### Environment of this check
Still fails on the main snapshot of 11 December 2026, macOS arm64. `swift -version`:
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```

Stack dump on that snapshot:
```
Assertion failed: (!tupleTy.containsPackExpansionType() && "can't extract elements from tuples containing pack expansions " "right now"), function extractElements, file RValue.cpp, line 704.
Stack dump:
1.	Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ASTLoweringRequest(Lowering AST to SIL for file "repro.swift")
4.	While silgen visitDecl 'g(_:)' (at repro.swift:2:1)
5.	While silgen emitFunction SIL function "@$s4null1gyyxxQp_t_tRvzlF".
 for 'g(_:)' (at repro.swift:2:1)
6.	While silgen emitApplyExpr expression at [repro.swift:2:40 - line:2:43] RangeText="f(t"
 #0 llvm::sys::PrintStackTrace(llvm::raw_ostream&, int)
 #1 llvm::sys::RunSignalHandlers()
 #2 SignalHandler(int, __siginfo*, void*)
 #3 0x000000018f0ca144
 #4 0x000000018a100960
 #5 0x000000018a194480
 #6 0x000000018a1936c8
 #7 swift::Lowering::RValue::copy(swift::Lowering::SILGenFunction&, swift::SILLocation) const & (.cold.1)
 #8 swift::Lowering::RValue::extractElements(llvm::SmallVectorImpl<swift::Lowering::RValue>&) &&
 #9 swift::Lowering::ArgumentSourceExpansion::ArgumentSourceExpansion(swift::Lowering::SILGenFunction&, swift::Lowering::ArgumentSource&&, bool)
#10 (anonymous namespace)::ArgEmitter::emit(swift::Lowering::ArgumentSource&&, swift::Lowering::AbstractionPattern, bool, std::__1::optional<swift::AnyFunctionType::Param>)
#11 (anonymous namespace)::ArgEmitter::emitSingleArg(swift::Lowering::ArgumentSource&&, swift::Lowering::AbstractionPattern, bool, std::__1::optional<swift::AnyFunctionType::Param>)
#12 (anonymous namespace)::ArgEmitter::emitPreparedArgs(swift::Lowering::PreparedArguments&&, swift::Lowering::AbstractionPattern, llvm::ArrayRef<swift::LifetimeDependenceInfo>, unsigned int)
#13 (anonymous namespace)::CallSite::emit(swift::Lowering::SILGenFunction&, swift::Lowering::AbstractionPattern, swift::CanTypeWrapper<swift::SILFunctionType>, llvm::ArrayRef<swift::LifetimeDependenceInfo>, unsigned int, (anonymous namespace)::ParamLowering&, llvm::SmallVectorImpl<swift::Lowering::ManagedValue>&, llvm::SmallVectorImpl<(anonymous namespace)::DelayedArgument>&, swift::ForeignInfo const&) &&
#14 (anonymous namespace)::CallEmission::emitArgumentsForNormalApply(swift::Lowering::AbstractionPattern, swift::CanTypeWrapper<swift::SILFunctionType>, llvm::ArrayRef<swift::LifetimeDependenceInfo>, swift::ForeignInfo const&, llvm::SmallVectorImpl<swift::Lowering::ManagedValue>&, std::__1::optional<swift::SILLocation>&)
#15 (anonymous namespace)::CallEmission::apply(swift::Lowering::SGFContext)
```

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed.

