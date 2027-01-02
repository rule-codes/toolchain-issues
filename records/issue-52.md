# Record of issue #52: DiagnoseStaticExclusivity crashes on an `@inlinable` Span getter that switches over a noncopyable enum with library evolution

## Text of the issue before it was cut (1 January 2027)

Reproducer: [`swift-issue-static-exclusivity-library-evolution-noncopyable-span`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-static-exclusivity-library-evolution-noncopyable-span)

**Found.** The SIL pass DiagnoseStaticExclusivity crashes the compiler on an `@inlinable` `span` getter that switches over a `~Copyable` enum, when the module is built with library evolution. The getter returns the `span` of the enum's payload, which is itself a `~Copyable` struct with an `@inlinable`, `@_lifetime(borrow self)` getter. The harness counts the bug as fired when the compiler output contains "DiagnoseStaticExclusivity" or "dereferencing end() iterator". The folder says that release builds of the compiler crash only some of the time, so the harness compiles up to three times before it concludes that the bug did not fire.

**Where it fires.** The test expects the bug on every platform (`when: { true }`). In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS and Windows) passed, so the trigger ran on each of them and the crash fired, the main snapshot included.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

#### Owner

swiftlang/swift

#### Why this owner

`swiftc` crashes in the DiagnoseStaticExclusivity SIL diagnostic pass while it compiles the source.

#### Minimal reproduction

```swift
public struct A<E>: ~Copyable {
  @usableFromInline var p: UnsafePointer<E>
  public var span: Span<E> {
    @inlinable @_lifetime(borrow self) get { unsafe _overrideLifetime(Span(_unsafeStart: p, count: 1), borrowing: self) }
  }
}

public enum Small<E>: ~Copyable {
  case a(A<E>)

  public var span: Span<E> {
    @inlinable @_lifetime(borrow self) get {
      switch self {
      case .a(let x): return x.span
      }
    }
  }
}
```

```sh
swiftc -enable-library-evolution -enable-experimental-feature Lifetimes -c repro.swift -o repro.o
```

## Report

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

`swift-frontend` crashes in a SIL diagnostic pass on one file with no import.

### Upstream action

New issue

### Crash signature

```
crashed: yes
assertion: (Ptr != End && "dereferencing end() iterator")
phase: While running pass #28 SILClosureGroupTransform
frame 0: ./nptl/pthread_kill.c:44:76
frame 1: ./nptl/pthread_kill.c:78:10
frame 2: ./nptl/pthread_kill.c:89:10
frame 3: ./signal/../sysdeps/posix/raise.c:27:6
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces (segfault on about half of the runs) |
| 6.5.x-snapshot-2026-12-11 | Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

Ubuntu 24.04 x86_64, run 2027-01-01 with the reproduction below (6.5.x and main are assertion builds, 6.4.4 is not).

### Regression range

Not known: no older release was run.

### Duplicate search

Searched swiftlang/swift on 2027-01-01, open and closed, issues and pull requests, with `gh api -X GET search/issues` and `is:issue` or `is:pr`: word searches, the equivalent of

- `gh search issues <terms> --repo swiftlang/swift`
- `gh search prs <terms> --repo swiftlang/swift`

Terms: `DiagnoseStaticExclusivity library evolution crash`; `DiagnoseStaticExclusivity Span switch`; `DiagnoseStaticExclusivity AccessStorage DenseMap`.

No match.

Verdict: no duplicate found. File a new issue.

### Minimal reproduction

```swift
public struct A: ~Copyable {
  public var span: Span<Int> { Span() }
}
public enum B: ~Copyable {
  case a(A)
  @inlinable var span: Span<Int> {
    switch self { case .a(let x): x.span }
  }
}
```

```sh
swiftc -enable-library-evolution -enable-experimental-feature Lifetimes -c r.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a generic enum over a pointer-holding struct with `@_lifetime` annotations (the record's text).
- `issue-reduce 52f.swift -- swiftc -enable-library-evolution -enable-experimental-feature Lifetimes -c {} -o /dev/null` on main-snapshot-2026-12-11 reached a fixed point (`Reduced 194 → 187 bytes (9 lines) in 3 steps, 51 runs, 2 passes (last pass kept nothing: fixed point)`). Its one deletion, the returned value, leaves invalid code and is not adopted.
- Independent review: reproduced on main-snapshot-2026-12-11 from the draft alone, on Linux x86_64, 2027-01-01, in a second round; nothing could be removed from valid code. The first round removed `public` on the enum's getter.

### Upstream draft

**Title:** DiagnoseStaticExclusivity crashes on an @inlinable Span getter that switches over a noncopyable enum with library evolution

### Description
With library evolution, an `@inlinable` getter that returns the `span` of an enum payload crashes the compiler in the `DiagnoseStaticExclusivity` pass.

### Reproduction
```swift
public struct A: ~Copyable {
  public var span: Span<Int> { Span() }
}
public enum B: ~Copyable {
  case a(A)
  @inlinable var span: Span<Int> {
    switch self { case .a(let x): x.span }
  }
}
```

```sh
swiftc -enable-library-evolution -enable-experimental-feature Lifetimes -c r.swift
```

### Stack dump
```
swift-frontend: llvm-project/llvm/include/llvm/ADT/DenseMap.h:1374: reference llvm::DenseMapIterator<swift::AccessStorage, (anonymous namespace)::AccessInfo>::operator*() const [KeyT = swift::AccessStorage, ValueT = (anonymous namespace)::AccessInfo, KeyInfoT = llvm::DenseMapInfo<swift::AccessStorage>, Bucket = llvm::detail::DenseMapPair<swift::AccessStorage, (anonymous namespace)::AccessInfo>, IsConst = false]: Assertion `Ptr != End && "dereferencing end() iterator"' failed.
Please submit a bug report (https://swift.org/contributing/#reporting-bugs) and include the crash backtrace.
Stack dump:
1.	Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ExecuteSILPipelineRequest(Run pipelines { Mandatory Diagnostic Passes + Enabling Optimization Passes } on SIL for r)
4.	While running pass #28 SILClosureGroupTransform "DiagnoseStaticExclusivity" on the group of SILFunction "@$s1r1BO4spans4SpanVySiGvg".
 for getter for span (at r.swift:6:18)
 #0 0x000055cdc918abfb llvm::sys::PrintStackTrace(llvm::raw_ostream&, int) (<toolchain>/usr/bin/swift-frontend+0x98adbfb)
 #1 0x000055cdc9187ae1 llvm::sys::RunSignalHandlers() (<toolchain>/usr/bin/swift-frontend+0x98aaae1)
 #2 0x000055cdc918b9ab SignalHandler(int, siginfo_t*, void*) Signals.cpp:0:0
 #3 0x00007f410a445330 (/lib/x86_64-linux-gnu/libc.so.6+0x45330)
 #4 0x00007f410a49e8fc __pthread_kill_implementation ./nptl/pthread_kill.c:44:76
 #5 0x00007f410a49e8fc __pthread_kill_internal ./nptl/pthread_kill.c:78:10
 #6 0x00007f410a49e8fc pthread_kill ./nptl/pthread_kill.c:89:10
 #7 0x00007f410a44527e raise ./signal/../sysdeps/posix/raise.c:27:6
 #8 0x00007f410a4288ff abort ./stdlib/abort.c:81:7
 #9 0x00007f410a42881b _nl_load_domain ./intl/loadmsgcat.c:1177:9
#10 0x00007f410a43b517 (/lib/x86_64-linux-gnu/libc.so.6+0x3b517)
#11 0x000055cdc1aa3a4e (anonymous namespace)::DiagnoseStaticExclusivity::run() DiagnoseStaticExclusivity.cpp:0:0
#12 0x000055cdc16ae64a swift::SILPassManager::runTransformBody(swift::SILTransform*, llvm::function_ref<void ()>) (<toolchain>/usr/bin/swift-frontend+0x1dd164a)
#13 0x000055cdc16b3094 swift::SILPassManager::runClosureGroupPass(unsigned int) (<toolchain>/usr/bin/swift-frontend+0x1dd6094)
#14 0x000055cdc16b18fb swift::SILPassManager::runClosureGroupPasses(unsigned int, unsigned int) (<toolchain>/usr/bin/swift-frontend+0x1dd48fb)
#15 0x000055cdc16b128d swift::SILPassManager::execute() (<toolchain>/usr/bin/swift-frontend+0x1dd428d)
#16 0x000055cdc16aac18 swift::SILPassManager::executePassPipelinePlan(swift::SILPassPipelinePlan const&) (<toolchain>/usr/bin/swift-frontend+0x1dcdc18)
#17 0x000055cdc16aabcd swift::ExecuteSILPipelineRequest::evaluate(swift::Evaluator&, swift::SILPipelineExecutionDescriptor) const (<toolchain>/usr/bin/swift-frontend+0x1dcdbcd)
#18 0x000055cdc16db7fa swift::SimpleRequest<swift::ExecuteSILPipelineRequest, std::tuple<> (swift::SILPipelineExecutionDescriptor), (swift::RequestFlags)1>::evaluateRequest(swift::ExecuteSILPipelineRequest const&, swift::Evaluator&) crtstuff.c:0:0
#19 0x000055cdc16bad25 swift::ExecuteSILPipelineRequest::OutputType swift::Evaluator::getResultUncached<swift::ExecuteSILPipelineRequest, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'()>(swift::ExecuteSILPipelineRequest const&, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'())::'lambda'()::operator()() const crtstuff.c:0:0
#20 0x000055cdc16bac71 swift::ExecuteSILPipelineRequest::OutputType swift::Evaluator::getResultUncached<swift::ExecuteSILPipelineRequest, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'()>(swift::ExecuteSILPipelineRequest const&, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'()) crtstuff.c:0:0
```

### Expected behavior
The file compiles, or is diagnosed.

### Environment
```
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: x86_64-unknown-linux-gnu
Build config: +assertions
```
Ubuntu 24.04, x86_64. This is the main snapshot of 2026-12-11.

### Additional information
- The stack dump is abridged: it stops after frame #20, the program arguments are left out, and paths are shortened.
- Also crashes on the 6.5.x snapshot of 2026-12-11. Swift 6.4.4 (no assertions) segfaults in the same pass on about half of the runs and exits 0 on the others.
- Without `-enable-library-evolution`, without `@inlinable`, or with `@frozen` on `B`, it compiles.

An AI agent drafted this report.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed. A filing needs Coen's explicit yes.
