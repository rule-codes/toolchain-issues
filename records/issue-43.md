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

### Minimal reproduction

```swift
enum E: Error {}
[{ () throws(E) in }]
```

```sh
swiftc -c r.swift
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a closure cast to `@Sendable` and passed to a generic parameter of a method (the record's text).
- `issue-reduce 43c.swift -- swiftc -c {} -o /dev/null` on main-snapshot-2026-12-11: `Reduced 39 → 39 bytes (2 lines) in 2 steps, 11 runs, 2 passes (last pass kept nothing: fixed point)`.
- By hand: the cast, the generic function, the parameter and `_ =` removed. Without the array, or with `throws(any Error)` or `throws(Never)`, it compiles.
- Independent review: reproduced on main-snapshot-2026-12-11 from the draft alone, on Linux x86_64, 2027-01-01, in a third round; nothing could be removed. The first two rounds each removed an ingredient.

### Upstream draft

**Title:** Compiler crash on a closure with explicit typed throws on a `throws(E)` closure literal inside an array literal

### Description
A closure literal written with `throws(E)`, where `E` is an error enum declared in the same file, inside an array literal crashes the compiler while it lowers the closure.

### Reproduction
```swift
enum E: Error {}
[{ () throws(E) in }]
```

```sh
swiftc -c r.swift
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
 #0 0x000055aa18528bfb llvm::sys::PrintStackTrace(llvm::raw_ostream&, int) (<toolchain>/usr/bin/swift-frontend+0x98adbfb)
 #1 0x000055aa18525ae1 llvm::sys::RunSignalHandlers() (<toolchain>/usr/bin/swift-frontend+0x98aaae1)
 #2 0x000055aa185299ab SignalHandler(int, siginfo_t*, void*) Signals.cpp:0:0
 #3 0x00007fa95f245330 (/lib/x86_64-linux-gnu/libc.so.6+0x45330)
 #4 0x00007fa95f29e8fc __pthread_kill_implementation ./nptl/pthread_kill.c:44:76
 #5 0x00007fa95f29e8fc __pthread_kill_internal ./nptl/pthread_kill.c:78:10
 #6 0x00007fa95f29e8fc pthread_kill ./nptl/pthread_kill.c:89:10
 #7 0x00007fa95f24527e raise ./signal/../sysdeps/posix/raise.c:27:6
 #8 0x00007fa95f2288ff abort ./stdlib/abort.c:81:7
 #9 0x000055aa107ffa3e swift::verificationFailure(llvm::Twine const&, swift::SILFunction const*, llvm::function_ref<void (swift::SILPrintContext&)>) (<toolchain>/usr/bin/swift-frontend+0x1b84a3e)
#10 0x000055aa10801281 swift::SILFunction::verify(swift::CalleeCache*, swift::DominanceInfo*, bool, bool) const (<toolchain>/usr/bin/swift-frontend+0x1b86281)
#11 0x000055aa108635d9 swift::Lowering::SILGenModule::postEmitFunction(swift::SILDeclRef, swift::SILFunction*) crtstuff.c:0:0
#12 0x000055aa10862177 swift::Lowering::SILGenModule::emitFunctionDefinition(swift::SILDeclRef, swift::SILFunction*) crtstuff.c:0:0
#13 0x000055aa1086d176 void llvm::function_ref<void ()>::callback_fn<swift::Lowering::SILGenModule::emitClosure(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&)::$_0>(long) SILGen.cpp:0:0
#14 0x000055aa1071b4bf swift::Lowering::TypeConverter::withClosureTypeInfo(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&, llvm::function_ref<void ()>) (<toolchain>/usr/bin/swift-frontend+0x1aa04bf)
#15 0x000055aa10866081 swift::Lowering::SILGenModule::emitClosure(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&) crtstuff.c:0:0
#16 0x000055aa108f4a80 (anonymous namespace)::RValueEmitter::emitClosureReference(swift::AbstractClosureExpr*, swift::Lowering::FunctionTypeInfo const&) SILGenExpr.cpp:0:0
#17 0x000055aa108f4459 (anonymous namespace)::RValueEmitter::visitAbstractClosureExpr(swift::AbstractClosureExpr*, swift::Lowering::SGFContext) SILGenExpr.cpp:0:0
#18 0x000055aa108dba3f swift::ASTVisitor<(anonymous namespace)::RValueEmitter, swift::Lowering::RValue, void, void, void, void, void, swift::Lowering::SGFContext>::visit(swift::Expr*, swift::Lowering::SGFContext) SILGenExpr.cpp:0:0
#19 0x000055aa108c840c swift::Lowering::SILGenFunction::emitRValueAsSingleValue(swift::Expr*, swift::Lowering::SGFContext) crtstuff.c:0:0
#20 0x000055aa1089fc43 swift::Lowering::SILGenFunction::emitConvertedRValue(swift::SILLocation, swift::Lowering::Conversion const&, swift::Lowering::SGFContext, llvm::function_ref<swift::Lowering::ManagedValue (swift::Lowering::SILGenFunction&, swift::SILLocation, swift::Lowering::SGFContext)>) crtstuff.c:0:0
```

### Expected behavior
The file compiles.

### Environment
```
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: x86_64-unknown-linux-gnu
Build config: +assertions
```
Ubuntu 24.04, x86_64. This is the main snapshot of 2026-12-11.

### Additional information
- The stack dump is abridged: it stops after frame #20, the program arguments are left out, and paths are shortened.
- Also crashes on the 6.5.x snapshot of 2026-12-11 and on Swift 6.4.4 (there in IRGen).
- Passing the closure to a generic parameter, `func f<V>(_: V) {}`, crashes the same way.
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

Not filed. A filing needs Coen's explicit yes.
