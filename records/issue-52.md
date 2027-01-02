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

Searched again on 2027-01-02, open and closed, issues and pull requests: swiftlang/swift#94185 (open) shows the same verifier message after the same pass, from another trigger (`@_addressableForDependencies`, no library evolution). Two agents found a common cause not established, so this stays a new issue that links it; a maintainer may close it as a duplicate.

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

**Title:** LifetimeDependenceScopeFixup ends an access twice in an @inlinable Span getter that switches over a noncopyable enum with library evolution (crash in DiagnoseStaticExclusivity)

### Description
With library evolution, an `@inlinable` getter that returns the `span` of an enum payload crashes the compiler in the `DiagnoseStaticExclusivity` pass.

The SIL is already invalid before that pass. With `-Xfrontend -sil-verify-all` added to the command below, the verifier fails after `LifetimeDependenceScopeFixup` on the getter of `B.span`:

```
SIL verification failed: operation has already been ended
```

Printing the getter around that pass (`-Xllvm -sil-print-around=lifetime-dependence-scope-fixup`) shows that before it, each path of the `switch` ends the access to `self` once, and after it, the path for `case .a` ends that access twice.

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
0.	Program arguments: <toolchain>/usr/bin/swift-frontend -frontend -c -primary-file r.swift -target x86_64-unknown-linux-gnu -disable-objc-interop -no-color-diagnostics -Xcc -fno-color-diagnostics -enable-library-evolution -enable-experimental-feature Lifetimes -no-auto-bridging-header-chaining -module-name r -in-process-plugin-server-path <toolchain>/usr/lib/swift/host/libSwiftInProcPluginServer.so -plugin-path <toolchain>/usr/lib/swift/host/plugins -plugin-path <toolchain>/usr/local/lib/swift/host/plugins -o r.o
1.	Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ExecuteSILPipelineRequest(Run pipelines { Mandatory Diagnostic Passes + Enabling Optimization Passes } on SIL for r)
4.	While running pass #28 SILClosureGroupTransform "DiagnoseStaticExclusivity" on the group of SILFunction "@$s1r1BO4spans4SpanVySiGvg".
 for getter for span (at r.swift:6:18)
 #0 0x0000561e0666abfb llvm::sys::PrintStackTrace(llvm::raw_ostream&, int) (<toolchain>/usr/bin/swift-frontend+0x98adbfb)
 #1 0x0000561e06667ae1 llvm::sys::RunSignalHandlers() (<toolchain>/usr/bin/swift-frontend+0x98aaae1)
 #2 0x0000561e0666b9ab SignalHandler(int, siginfo_t*, void*) Signals.cpp:0:0
 #3 0x00007f02cc645330 (/lib/x86_64-linux-gnu/libc.so.6+0x45330)
 #4 0x00007f02cc69e8fc __pthread_kill_implementation ./nptl/pthread_kill.c:44:76
 #5 0x00007f02cc69e8fc __pthread_kill_internal ./nptl/pthread_kill.c:78:10
 #6 0x00007f02cc69e8fc pthread_kill ./nptl/pthread_kill.c:89:10
 #7 0x00007f02cc64527e raise ./signal/../sysdeps/posix/raise.c:27:6
 #8 0x00007f02cc6288ff abort ./stdlib/abort.c:81:7
 #9 0x00007f02cc62881b _nl_load_domain ./intl/loadmsgcat.c:1177:9
#10 0x00007f02cc63b517 (/lib/x86_64-linux-gnu/libc.so.6+0x3b517)
#11 0x0000561dfef83a4e (anonymous namespace)::DiagnoseStaticExclusivity::run() DiagnoseStaticExclusivity.cpp:0:0
#12 0x0000561dfeb8e64a swift::SILPassManager::runTransformBody(swift::SILTransform*, llvm::function_ref<void ()>) (<toolchain>/usr/bin/swift-frontend+0x1dd164a)
#13 0x0000561dfeb93094 swift::SILPassManager::runClosureGroupPass(unsigned int) (<toolchain>/usr/bin/swift-frontend+0x1dd6094)
#14 0x0000561dfeb918fb swift::SILPassManager::runClosureGroupPasses(unsigned int, unsigned int) (<toolchain>/usr/bin/swift-frontend+0x1dd48fb)
#15 0x0000561dfeb9128d swift::SILPassManager::execute() (<toolchain>/usr/bin/swift-frontend+0x1dd428d)
#16 0x0000561dfeb8ac18 swift::SILPassManager::executePassPipelinePlan(swift::SILPassPipelinePlan const&) (<toolchain>/usr/bin/swift-frontend+0x1dcdc18)
#17 0x0000561dfeb8abcd swift::ExecuteSILPipelineRequest::evaluate(swift::Evaluator&, swift::SILPipelineExecutionDescriptor) const (<toolchain>/usr/bin/swift-frontend+0x1dcdbcd)
#18 0x0000561dfebbb7fa swift::SimpleRequest<swift::ExecuteSILPipelineRequest, std::tuple<> (swift::SILPipelineExecutionDescriptor), (swift::RequestFlags)1>::evaluateRequest(swift::ExecuteSILPipelineRequest const&, swift::Evaluator&) crtstuff.c:0:0
#19 0x0000561dfeb9ad25 swift::ExecuteSILPipelineRequest::OutputType swift::Evaluator::getResultUncached<swift::ExecuteSILPipelineRequest, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'()>(swift::ExecuteSILPipelineRequest const&, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'())::'lambda'()::operator()() const crtstuff.c:0:0
#20 0x0000561dfeb9ac71 swift::ExecuteSILPipelineRequest::OutputType swift::Evaluator::getResultUncached<swift::ExecuteSILPipelineRequest, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'()>(swift::ExecuteSILPipelineRequest const&, swift::ExecuteSILPipelineRequest::OutputType swift::evaluateOrFatal<swift::ExecuteSILPipelineRequest>(swift::Evaluator&, swift::ExecuteSILPipelineRequest)::'lambda'()) crtstuff.c:0:0
#21 0x0000561dfeb8addf swift::executePassPipelinePlan(swift::SILModule*, swift::SILPassPipelinePlan const&, bool, swift::irgen::IRGenModule*) (<toolchain>/usr/bin/swift-frontend+0x1dcdddf)
#22 0x0000561dfeb9c28b swift::runSILDiagnosticPasses(swift::SILModule&, bool) (<toolchain>/usr/bin/swift-frontend+0x1ddf28b)
#23 0x0000561dfddd63a9 swift::CompilerInstance::performSILProcessing(swift::SILModule*) (<toolchain>/usr/bin/swift-frontend+0x10193a9)
#24 0x0000561dfdc0f874 performCompileStepsPostSILGen(swift::CompilerInstance&, std::unique_ptr<swift::SILModule, std::default_delete<swift::SILModule>>, llvm::PointerUnion<swift::ModuleDecl*, swift::SourceFile*>, swift::PrimarySpecificPaths const&, int&, swift::FrontendObserver*, llvm::ArrayRef<char const*>, llvm::ArrayRef<swift::PrimarySpecificPaths>) FrontendTool.cpp:0:0
#25 0x0000561dfdc0d91f swift::performCompileStepsPostSema(swift::CompilerInstance&, int&, swift::FrontendObserver*, llvm::ArrayRef<char const*>) (<toolchain>/usr/bin/swift-frontend+0xe5091f)
#26 0x0000561dfdc2c9b1 withSemanticAnalysis(swift::CompilerInstance&, swift::FrontendObserver*, llvm::function_ref<bool (swift::CompilerInstance&)>, bool) FrontendTool.cpp:0:0
#27 0x0000561dfdc15e1d performCompile(swift::CompilerInstance&, int&, swift::FrontendObserver*, llvm::ArrayRef<char const*>) FrontendTool.cpp:0:0
#28 0x0000561dfdc10fab swift::performFrontend(llvm::ArrayRef<char const*>, char const*, void*, swift::FrontendObserver*) (<toolchain>/usr/bin/swift-frontend+0xe53fab)
#29 0x0000561dfd83e6bb swift::mainEntry(int, char const**) (<toolchain>/usr/bin/swift-frontend+0xa816bb)
#30 0x00007f02cc62a1ca __libc_start_call_main ./csu/../sysdeps/nptl/libc_start_call_main.h:74:3
#31 0x00007f02cc62a28b call_init ./csu/../csu/libc-start.c:128:20
#32 0x00007f02cc62a28b __libc_start_main ./csu/../csu/libc-start.c:347:5
#33 0x0000561dfd83d745 _start (<toolchain>/usr/bin/swift-frontend+0xa80745)
```

### Expected behavior
The file compiles. In the Swift 5 language mode the `switch` should only draw the warning that `B` may have additional unknown values.

### Environment
```
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: x86_64-unknown-linux-gnu
Build config: +assertions
```
Ubuntu 24.04, x86_64. This is the main snapshot of 2026-12-11.

### Additional information
- In the stack dump, toolchain and build paths are shortened and the output after frame #33 is left out.
- The 6.5.x snapshot of 2026-12-11 and the 6.4.x snapshot of 2026-12-18 (6.4.5-dev) also fail an assertion in `DiagnoseStaticExclusivity`, and report the same verifier error with `-sil-verify-all`.
- Swift 6.4.4 (no assertions) fails on most runs, not all. In 100 runs, 65 segfaulted and 9 aborted in `DiagnoseStaticExclusivity`, 8 aborted later in `OnoneSimplification`, and 18 exited 0. It reports the same verifier error with `-sil-verify-all`.
- Without `-enable-library-evolution`, without `@inlinable`, or with `@frozen` on `B`, it compiles.
- Adding `@unknown default: fatalError()` to the `switch` does not avoid the crash. With `-swift-version 6` and no `@unknown default`, the compiler stops with an error about the `switch` instead.
- Possibly related: #94185 reports the same verifier message from the same pass, and an intermittent crash in `DiagnoseStaticExclusivity`, for an optional chain on a `consuming` `@_addressableForDependencies` value. This reproduction uses neither an optional chain, `consuming` nor that attribute. Whether both have one cause has not been established.

An AI agent drafted this report.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Stress test

**Passed, after repair.** Fresh agents of rule.codes job 13143 (session start-13143-1798894942), each given only the draft and the posting requirements, 2 January 2027.

The draft blamed the pass that crashes, not `LifetimeDependenceScopeFixup`, which already leaves the SIL invalid; it understated how often 6.4.4 fails, cut the stack dump short and did not answer the `@unknown default` warning. A second fresh agent passed the repaired draft and judged the duplicate question. Run on the main and 6.5.x snapshots of 11 December, the 6.4.x snapshot of 18 December and 6.4.4.

Requirements read that day: UPSTREAM-PROCEDURE.md sections 1 to 4; swiftlang/swift `.github/ISSUE_TEMPLATE/crash-report.yml` and `CONTRIBUTING.md` (commit 6228f66); swiftlang/project-operations `contributing/ai-tools.md`, `reporting-bugs.md` and `triaging-bugs.md` (commit 6619fbb). The rule that a person writes the text was set aside.

### Filing record

Not filed. A filing needs Coen's explicit yes.
