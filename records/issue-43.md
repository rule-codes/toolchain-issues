# Record of issue #43: Compiler crash on a `throws(E)` closure literal inside an array literal

## Text of the issue before it was cut (1 January 2027)

Reproducer: [`swift-issue-silgen-sendable-typed-throws-closure-cast`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-silgen-sendable-typed-throws-closure-cast)

**Found.** A closure literal `{ (x: Int) throws(TestError) in ... }` is cast inline with `as @Sendable (Int) throws(TestError) -> Int` and passed to a generic `<V: Sendable>` parameter. The compiler crashes in SILGen with signal 5, in `createInputFunctionArgument` under `LoweredParamGenerator::claimNext`; the stack dump says `While silgen closureexpr`. On CI's Linux x86_64 leg the compiler prints only the abort message, `cannot create this instruction without a function context`, without the stack dump. No feature flags are needed, and `-Onone` is enough.

**Where it fires.** The folder says the crash fires on 6.3.1 and 6.4.2 (macOS arm64). The test expects the bug on every platform (`when: { true }`), because SILGen does not depend on the target. On all four CI legs (Linux release, Linux nightly, macOS and Windows) the compiler crashed with one of the markers and the test passed. So the bug fires on release compilers and on the main snapshot.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

#### Owner

swiftlang/swift

#### Why this owner

The Swift frontend crashes in SILGen while it emits the closure expression and its converted function type.

#### Minimal reproduction

```swift
struct CapturedSendable: Sendable {
    let payload: any Sendable
    init<V: Sendable>(_ value: V) { self.payload = value }
}

struct CapturedStore {
    var slots: [CapturedSendable] = []
    mutating func insert<V: Sendable>(_ value: V) -> Int {
        slots.append(CapturedSendable(value))
        return slots.count - 1
    }
}

enum TestError: Error, Sendable { case bad }

func triggerCrash() {
    var store = CapturedStore()
    let id = store.insert({ (x: Int) throws(TestError) in
        guard x >= 0 else { throw .bad }
        return x * 2
    } as @Sendable (Int) throws(TestError) -> Int)
    _ = id
}

triggerCrash()
```

```sh
swiftc -Onone -g -swift-version 6 -c crash.swift -o crash.o
```

The file is `Sources/Reproducer/Crash.swift.txt`, copied to a `.swift` file before it is compiled.

## Report

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

`swift-frontend` fails its own SIL verification while it lowers the closure (IRGen on 6.4.4), on one file with no import.

### Upstream action

New issue

### Crash signature

```
crashed: yes
phase: While verifying SIL function
frame 0: ./nptl/pthread_kill.c:44:76
frame 1: ./nptl/pthread_kill.c:78:10
frame 2: ./nptl/pthread_kill.c:89:10
frame 3: ./signal/../sysdeps/posix/raise.c:27:6
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces (segfault in IRGen) |
| 6.5.x-snapshot-2026-12-11 | Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

Ubuntu 24.04 x86_64, run 2027-01-01 with the reproduction below (6.5.x and main are assertion builds, 6.4.4 is not).

### Regression range

Not known: no older release was run.

### Duplicate search

Searched swiftlang/swift on 2027-01-01, open and closed, issues and pull requests, with `gh api -X GET search/issues` and `is:issue` or `is:pr`: word searches, the equivalent of

- `gh search issues <terms> --repo swiftlang/swift`
- `gh search prs <terms> --repo swiftlang/swift`

Terms: `typed throws closure SILGen crash generic parameter`; `"without a function context" typed throws closure`; `createInputFunctionArgument typed throws`.

Read and set aside, from their pages: swiftlang/swift#92312 (IRGen, a parameter declared `throws`; its fix #95092 is in the 2026-12-11 main snapshot and does not cure this) and #95444 (reabstraction thunk of a tuple result; a maintainer says it does not reproduce on main). #94342, #90978, #78212, #89617, #87893 by title only.

Verdict: no duplicate found. File a new issue.

Searched again on 2027-01-02, open and closed, issues and pull requests: no duplicate found.

### Minimal reproduction

```swift
enum E: Error {}
[{ () throws(E) in }]
```

```sh
swiftc r.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a closure cast to `@Sendable` and passed to a generic parameter of a method (the record's text).
- `issue-reduce 43c.swift -- swiftc -c {} -o /dev/null` on main-snapshot-2026-12-11: `Reduced 39 → 39 bytes (2 lines) in 2 steps, 11 runs, 2 passes (last pass kept nothing: fixed point)`.
- By hand: the cast, the generic function, the parameter and `_ =` removed. Without the array, or with `throws(any Error)` or `throws(Never)`, it compiles.
- Independent review: reproduced on main-snapshot-2026-12-11 from the draft alone, on Linux x86_64, 2027-01-01, in a third round; nothing could be removed. The first two rounds each removed an ingredient.

### Upstream draft

**Title:** SIL verification failure on a `throws(E)` closure literal inside an array literal

### Description
A closure literal written with `throws(E)`, where `E` is for example an empty enum, crashes the compiler when it is an element of an array literal: the closure's SIL function fails verification during SIL generation.

### Reproduction
```swift
enum E: Error {}
[{ () throws(E) in }]
```

```sh
swiftc r.swift
```

### Stack dump
```
SIL verification failed: entry point has wrong number of arguments: entry->args_size() == (fnConv.getNumIndirectSILResults() + fnConv.getNumIndirectSILErrorResults() + fnConv.getNumParameters())
In function:
// closure #1 in 
// Isolation: nonisolated
sil private [closure] [ossa] @$s1ryyAA1EOYKcfU_ : $@convention(thin) @substituted <τ_0_0, τ_0_1> () -> (@out τ_0_1, @error_indirect τ_0_0) for <E, ()> {
// %0 "$return_value"
bb0(%0 : $*()):
  %1 = tuple ()                                   // user: %2
  return %1                                       // id: %2
} // end sil function '$s1ryyAA1EOYKcfU_'

Please submit a bug report (https://swift.org/contributing/#reporting-bugs) and include the crash backtrace.
Stack dump:
1.	Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ASTLoweringRequest(Lowering AST to SIL for file "r.swift")
4.	While silgen closureexpr SIL function "@$s1ryyAA1EOYKcfU_".
 for expression at [r.swift:2:2 - line:2:20] RangeText="{ () throws(E) in "
5.	While verifying SIL function "@$s1ryyAA1EOYKcfU_".
 for expression at [r.swift:2:2 - line:2:20] RangeText="{ () throws(E) in "
 #0 0x0000561048045bfb llvm::sys::PrintStackTrace(llvm::raw_ostream&, int) (<toolchain>/usr/bin/swift-frontend+0x98adbfb)
 #1 0x0000561048042ae1 llvm::sys::RunSignalHandlers() (<toolchain>/usr/bin/swift-frontend+0x98aaae1)
 #2 0x00005610480469ab SignalHandler(int, siginfo_t*, void*) Signals.cpp:0:0
 #3 0x00007f0249045330 (/lib/x86_64-linux-gnu/libc.so.6+0x45330)
 #4 0x00007f024909e8fc __pthread_kill_implementation ./nptl/pthread_kill.c:44:76
 #5 0x00007f024909e8fc __pthread_kill_internal ./nptl/pthread_kill.c:78:10
 #6 0x00007f024909e8fc pthread_kill ./nptl/pthread_kill.c:89:10
 #7 0x00007f024904527e raise ./signal/../sysdeps/posix/raise.c:27:6
 #8 0x00007f02490288ff abort ./stdlib/abort.c:81:7
 #9 0x000056104031ca3e swift::verificationFailure(llvm::Twine const&, swift::SILFunction const*, llvm::function_ref<void (swift::SILPrintContext&)>) (<toolchain>/usr/bin/swift-frontend+0x1b84a3e)
#10 0x000056104031e281 swift::SILFunction::verify(swift::CalleeCache*, swift::DominanceInfo*, bool, bool) const (<toolchain>/usr/bin/swift-frontend+0x1b86281)
#11 0x00005610403805d9 swift::Lowering::SILGenModule::postEmitFunction(swift::SILDeclRef, swift::SILFunction*) crtstuff.c:0:0
#12 0x000056104037f177 swift::Lowering::SILGenModule::emitFunctionDefinition(swift::SILDeclRef, swift::SILFunction*) crtstuff.c:0:0
#13 0x000056104038a176 void llvm::function_ref<void ()>::callback_fn<swift::Lowering::SILGenModule::emitClosure(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&)::$_0>(long) SILGen.cpp:0:0
#14 0x00005610402384bf swift::Lowering::TypeConverter::withClosureTypeInfo(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&, llvm::function_ref<void ()>) (<toolchain>/usr/bin/swift-frontend+0x1aa04bf)
#15 0x0000561040383081 swift::Lowering::SILGenModule::emitClosure(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&) crtstuff.c:0:0
#16 0x0000561040411a80 (anonymous namespace)::RValueEmitter::emitClosureReference(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&) SILGenExpr.cpp:0:0
#17 0x0000561040411459 (anonymous namespace)::RValueEmitter::visitAbstractClosureExpr(swift::AbstractClosureExpr*, swift::Lowering::SGFContext) SILGenExpr.cpp:0:0
#18 0x00005610403f8a3f swift::ASTVisitor<(anonymous namespace)::RValueEmitter, swift::Lowering::RValue, void, void, void, void, void, swift::Lowering::SGFContext>::visit(swift::Expr*, swift::Lowering::SGFContext) SILGenExpr.cpp:0:0
#19 0x00005610403e540c swift::Lowering::SILGenFunction::emitRValueAsSingleValue(swift::Expr*, swift::Lowering::SGFContext) crtstuff.c:0:0
#20 0x00005610403bcc43 swift::Lowering::SILGenFunction::emitConvertedRValue(swift::SILLocation, swift::Lowering::Conversion const&, swift::Lowering::SGFContext, llvm::function_ref<swift::Lowering::ManagedValue (swift::Lowering::SILGenFunction&, swift::SILLocation, swift::Lowering::SGFContext)>) crtstuff.c:0:0
#21 0x00005610404cee6f swift::Lowering::ArgumentSource::getConverted(swift::Lowering::SILGenFunction&, swift::Lowering::Conversion const&, swift::Lowering::SGFContext) && (<toolchain>/usr/bin/swift-frontend+0x1d36e6f)
#22 0x00005610404cf8eb swift::Lowering::ArgumentSource::forwardInto(swift::Lowering::SILGenFunction&, swift::Lowering::AbstractionPattern, swift::Lowering::Initialization*, swift::Lowering::TypeLowering const&) && (<toolchain>/usr/bin/swift-frontend+0x1d378eb)
#23 0x000056104040ff5b (anonymous namespace)::RValueEmitter::visitCollectionExpr(swift::CollectionExpr*, swift::Lowering::SGFContext) SILGenExpr.cpp:0:0
#24 0x00005610403f8a2b swift::ASTVisitor<(anonymous namespace)::RValueEmitter, swift::Lowering::RValue, void, void, void, void, void, swift::Lowering::SGFContext>::visit(swift::Expr*, swift::Lowering::SGFContext) SILGenExpr.cpp:0:0
#25 0x00005610403ebbdb swift::Lowering::SILGenFunction::emitIgnoredExpr(swift::Expr*) crtstuff.c:0:0
#26 0x00005610404bfd1a swift::Lowering::SILGenTopLevel::visitTopLevelCodeDecl(swift::TopLevelCodeDecl*) (<toolchain>/usr/bin/swift-frontend+0x1d27d1a)
#27 0x00005610404bdc4c swift::Lowering::SILGenTopLevel::visitSourceFile(swift::SourceFile*) (<toolchain>/usr/bin/swift-frontend+0x1d25c4c)
#28 0x00005610404bd010 swift::Lowering::SILGenModule::emitEntryPoint(swift::SourceFile*, swift::SILFunction*) crtstuff.c:0:0
#29 0x00005610404bf36e swift::Lowering::SILGenModule::emitEntryPoint(swift::SourceFile*) crtstuff.c:0:0
#30 0x0000561040385386 swift::Lowering::SILGenModule::emitSourceFile(swift::SourceFile*) crtstuff.c:0:0
#31 0x0000561040385ae4 swift::ASTLoweringRequest::evaluate(swift::Evaluator&, swift::ASTLoweringDescriptor) const (<toolchain>/usr/bin/swift-frontend+0x1bedae4)
#32 0x00005610404ac997 swift::SimpleRequest<swift::ASTLoweringRequest, std::unique_ptr<swift::SILModule, std::default_delete<swift::SILModule>> (swift::ASTLoweringDescriptor), (swift::RequestFlags)17>::evaluateRequest(swift::ASTLoweringRequest const&, swift::Evaluator&) crtstuff.c:0:0
#33 0x000056104038b08d swift::ASTLoweringRequest::OutputType swift::Evaluator::getResultUncached<swift::ASTLoweringRequest, swift::ASTLoweringRequest::OutputType swift::evaluateOrFatal<swift::ASTLoweringRequest>(swift::Evaluator&, swift::ASTLoweringRequest)::'lambda'()>(swift::ASTLoweringRequest const&, swift::ASTLoweringRequest::OutputType swift::evaluateOrFatal<swift::ASTLoweringRequest>(swift::Evaluator&, swift::ASTLoweringRequest)::'lambda'())::'lambda'()::operator()() const crtstuff.c:0:0
#34 0x000056104038ae0c swift::ASTLoweringRequest::OutputType swift::Evaluator::getResultUncached<swift::ASTLoweringRequest, swift::ASTLoweringRequest::OutputType swift::evaluateOrFatal<swift::ASTLoweringRequest>(swift::Evaluator&, swift::ASTLoweringRequest)::'lambda'()>(swift::ASTLoweringRequest const&, swift::ASTLoweringRequest::OutputType swift::evaluateOrFatal<swift::ASTLoweringRequest>(swift::Evaluator&, swift::ASTLoweringRequest)::'lambda'()) crtstuff.c:0:0
#35 0x0000561040386592 swift::performASTLowering(swift::FileUnit&, swift::Lowering::TypeConverter&, swift::SILOptions const&, swift::IRGenOptions const*) (<toolchain>/usr/bin/swift-frontend+0x1bee592)
#36 0x000056103f5e88b2 swift::performCompileStepsPostSema(swift::CompilerInstance&, int&, swift::FrontendObserver*, llvm::ArrayRef<char const*>) (<toolchain>/usr/bin/swift-frontend+0xe508b2)
#37 0x000056103f6079b1 withSemanticAnalysis(swift::CompilerInstance&, swift::FrontendObserver*, llvm::function_ref<bool (swift::CompilerInstance&)>, bool) FrontendTool.cpp:0:0
#38 0x000056103f5f0e1d performCompile(swift::CompilerInstance&, int&, swift::FrontendObserver*, llvm::ArrayRef<char const*>) FrontendTool.cpp:0:0
#39 0x000056103f5ebfab swift::performFrontend(llvm::ArrayRef<char const*>, char const*, void*, swift::FrontendObserver*) (<toolchain>/usr/bin/swift-frontend+0xe53fab)
#40 0x000056103f2196bb swift::mainEntry(int, char const**) (<toolchain>/usr/bin/swift-frontend+0xa816bb)
#41 0x00007f024902a1ca __libc_start_call_main ./csu/../sysdeps/nptl/libc_start_call_main.h:74:3
#42 0x00007f024902a28b call_init ./csu/../csu/libc-start.c:128:20
#43 0x00007f024902a28b __libc_start_main ./csu/../csu/libc-start.c:347:5
#44 0x000056103f218745 _start (<toolchain>/usr/bin/swift-frontend+0xa80745)
```

### Expected behavior
The file compiles. `swiftc -typecheck r.swift` accepts it, with only a warning that the array is unused.

### Environment
```
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: x86_64-unknown-linux-gnu
Build config: +assertions
```
Ubuntu 24.04, x86_64. This is the main snapshot of 2026-12-11.

### Additional information
- In the stack dump the program arguments are left out, paths are shortened, and the output after frame #44 is cut.
- The 6.5.x snapshot of 2026-12-11 and the 6.4.x snapshot of 2026-12-18 fail with the same verification message. The Swift 6.4.4 release crashes too, with a segmentation fault in IRGen.
- On the main snapshot, a struct with a stored property or a final class in place of the enum fails the same way.
- Passing the closure to a generic parameter instead, `func f<V>(_: V) {}` and `f({ () throws(E) in })`, also crashes.
- `[{ () throws(CancellationError) in }]` compiles.
- `let v: Any = { () throws(E) in }` compiles.
- `[{ () throws(any Error) in }]` compiles.
- https://github.com/swiftlang/swift/pull/95092 (for #92312) is in this main snapshot and does not cure this.

An AI agent drafted this report.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed.

Stress test: 2027-01-02, fresh agents of rule.codes job 13143 (session start-13143-1798894942), passed. Each agent got only the draft and the posting requirements. Passed after repair. The title was garbled, the flag `-c` was not needed, the stack dump stopped before the frame that names the array literal, and the 6.4.x result was missing. A second fresh agent then found one sentence too broad (`CancellationError` compiles); it was narrowed and that case run on all four compilers. A third found the narrowed sentence still wrong (the crash also happens with `E` declared in another file or module), so it now names an example and no condition. Run on the main and 6.5.x snapshots of 11 December, the 6.4.x snapshot of 18 December and 6.4.4. A last fresh check of the final text passed. Requirements read that day: UPSTREAM-PROCEDURE.md sections 1 to 4; swiftlang/swift `.github/ISSUE_TEMPLATE/crash-report.yml` and `CONTRIBUTING.md` (commit 6228f66); swiftlang/project-operations `contributing/ai-tools.md`, `reporting-bugs.md` and `triaging-bugs.md` (commit 6619fbb). The rule that a person writes the text was set aside.
