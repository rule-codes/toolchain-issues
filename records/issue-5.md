# Record of issue #5: swiftc crashes in MoveOnlyTypeEliminator converting a borrowing class parameter to AnyObject

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-borrowing-class-to-anyobject-conversion`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-borrowing-class-to-anyobject-conversion)

**Found.** Converting a `borrowing` class parameter to `AnyObject` (`_ = s as AnyObject`) crashes the compiler. A release toolchain crashes in MoveOnlyTypeEliminator with "Unhandled SIL Instruction" on an `init_existential_ref`. An assertions toolchain's SIL verifier rejects the same `init_existential_ref` of a `@moveOnly` value first, with "SIL verification failed: init_existential_ref". The folder counts as fixed either a clean compile or the move checker's error "is borrowed and cannot be consumed".

**Where it fires.** The folder does not limit the bug to a platform or toolchain. The test expects it everywhere (`when: { true }`) and accepts either crash signature. In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS, Windows) passed, so the trigger ran and the bug fired on each of them.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder says `swiftlang/swift#90656` made the compiler produce the move checker's "is borrowed and cannot be consumed" error for this source, and that `swiftlang/swift#91552` backed that change out, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` crashes in the SIL pipeline: in the MoveOnlyTypeEliminator pass on release builds, and in the SIL verifier on assertions builds.

### Upstream action

Reopen request on a closed issue that still reproduces

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: yes
phase: While verifying SIL function
frame 0: swift::verificationFailure
frame 1: SILVerifierBase<SILVerifier>::visitInitExistentialRefInst
frame 2: SILVerifier::visitSILBasicBlock
frame 3: swift::SILFunction::verify
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | different crash |
Posted by `issue-check 5 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64. 6.4.4 is a release toolchain without assertions.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift MoveOnlyTypeEliminator`: #76819 open [6.0] Compiler crashes on SILFunctionTransform "MoveOnlyTypeEliminator" on SILFunction; #78967 open The compiler crashes when `actor` has `borrowing func` that contains nested `@Sendable func` involving `self`.; #87454 open UNREACHABLE executed at swift/lib/SILOptimizer/Mandatory/MoveOnlyWrappedTypeEliminator.cpp:87; #86458 closed Compiler crash: `borrowing` parameter in actor method captured by closure; #86530 closed SIL verification failed: init_existential_ref operand must be lowered to the right abstraction level for the existential; #83812 closed Nonisolated nonsending closure called from nonisolated nonsending function does not inherit caller actor; #77456 closed Unhandled SIL instruction when borrowing parameter packs; #74628 closed UNREACHABLE executed at lib/SILOptimizer/Mandatory/MoveOnlyWrappedTypeEliminator.cpp:56!
- `gh search prs --repo swiftlang/swift MoveOnlyTypeEliminator`: #94205 merged [DebugInfo] [SILGen] Fix missing argno for consuming parameter; #94133 closed [Opaque Values] keep the store_borrow of a trivial addressable argument; #93114 merged [Opaque Values] Move address lowering after the MoveChecker
- `gh search issues --repo swiftlang/swift borrowing AnyObject crash`: #86458 closed Compiler crash: `borrowing` parameter in actor method captured by closure; #86530 closed SIL verification failed: init_existential_ref operand must be lowered to the right abstraction level for the existential; #48252 closed [SR-5682] Passing `self` into superclass's initializer compiles differently on Swift 3 and Swift 4
- `gh search prs --repo swiftlang/swift borrowing AnyObject crash`: #90656 merged Fixes #86458 and #86530

Verdict: #86530 (closed as completed by #90656) has the same SIL verifier message for this shape; the main snapshot of 2026-12-11 still fails with it. Reopen request on swiftlang/swift#86530.

### Minimal reproduction

```swift
class S {}
func f(_ s: borrowing S) { _ = s as AnyObject }
```

```sh
swiftc -c repro.swift -o repro.o
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 59 → 59 bytes (2 lines) in 2 steps, 21 runs, 2 passes (last pass kept nothing: fixed point), 6 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient, so that file is kept.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove: `borrowing` and the existential conversion are needed. All tested claims held.

### Upstream draft

**Title:** Converting a `borrowing` class parameter to `AnyObject` still crashes the compiler after the fix was backed out

### Summary
This issue was closed by https://github.com/swiftlang/swift/pull/90656. https://github.com/swiftlang/swift/pull/91552 ("Back-out a few `borrowing` parameter crasher fixes") then backed that change out, and the crash is back on main. A `borrowing` class parameter converted to `AnyObject` produces an `init_existential_ref` of a `@moveOnly` value. On main the SIL verifier rejects it right after SILGen. On a release toolchain the MoveOnlyTypeEliminator pass crashes on the same instruction. Please reopen this issue. https://github.com/swiftlang/swift/issues/86458, closed by the same pull request, is the same crash through a closure capture.

### Reproduction
```swift
class S {}
func f(_ s: borrowing S) { _ = s as AnyObject }
```

```sh
swiftc -c repro.swift -o repro.o
```

### Expected result
The file compiles, or the move checker reports that `s` is borrowed and cannot be consumed (the result while swiftlang/swift#90656 was in place).

### Actual result
```
SIL verification failed: init_existential_ref operand must be lowered to the right abstraction level for the existential
  $@moveOnly S
  $S
Verifying instruction:
     %6 = copy_value %5 : $@moveOnly S            // user: %7
->   %7 = init_existential_ref %6 : $@moveOnly S : $S, $AnyObject // users: %9, %8
4.	While silgen visitDecl 'f(_:)' (at repro.swift:2:1)
5.	While silgen emitFunction SIL function "@$s5repro1fyyAA1SCF".
6.	While verifying SIL function "@$s5repro1fyyAA1SCF".
#10 SILVerifierBase<SILVerifier>::visitInitExistentialRefInst(swift::InitExistentialRefInst*) SILVerifier.cpp
#12 swift::SILFunction::verify(...) const
#13 swift::Lowering::SILGenModule::postEmitFunction(swift::SILDeclRef, swift::SILFunction*)
```

### What it needs
- A `borrowing` parameter of class type, converted to an existential (`as AnyObject`).
- No flags. It fails at the default optimization level.

### Toolchain
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: SIL verifier failure after SILGen, as shown.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: crashes (signal 11) with `Unhandled SIL Instruction:   %4 = init_existential_ref %2 : $S : $S, $AnyObject` while running the pass `MoveOnlyTypeEliminator` on `f(_:)`.
- Swift 6.4.3 with assertions on Windows, and Apple Swift 6.4.2 (Xcode) on macOS: crash.

### Environment of this check
Still fails on the main snapshot of 11 December 2026, macOS arm64. `swift -version`:
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```

Stack dump on that snapshot:
```
SIL verification failed: init_existential_ref operand must be lowered to the right abstraction level for the existential
  $@moveOnly S
  $S
Verifying instruction:
     %6 = copy_value %5 : $@moveOnly S            // user: %7
->   %7 = init_existential_ref %6 : $@moveOnly S : $S, $AnyObject // users: %9, %8
     ignored_use %7 : $AnyObject                  // id: %8
     destroy_value %7 : $AnyObject                // id: %9
In function:
// f(_:)
// Isolation: unspecified
sil hidden [ossa] @$s5repro1fyyAA1SCF : $@convention(thin) (@guaranteed S) -> () {
// %0 "s"                                         // users: %11, %1
bb0(%0 : @noImplicitCopy @guaranteed $S):
  %1 = copyable_to_moveonlywrapper [guaranteed] %0 // user: %2
  %2 = copy_value %1                              // user: %3
  %3 = mark_unresolved_non_copyable_value [no_consume_or_assign] %2 // users: %12, %5, %4
  debug_value %3, let, name "s", argno 1          // id: %4
  %5 = begin_borrow %3                            // users: %10, %6
  %6 = copy_value %5                              // user: %7
  %7 = init_existential_ref %6 : $@moveOnly S : $S, $AnyObject // users: %9, %8
  ignored_use %7                                  // id: %8
  destroy_value %7                                // id: %9
  end_borrow %5                                   // id: %10
  end_formal_scope %0                             // id: %11
  destroy_value %3                                // id: %12
  %13 = tuple ()                                  // user: %14
  return %13                                      // id: %14
} // end sil function '$s5repro1fyyAA1SCF'
Stack dump:
1.	Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ASTLoweringRequest(Lowering AST to SIL for file "repro.swift")
4.	While silgen visitDecl 'f(_:)' (at repro.swift:2:1)
5.	While silgen emitFunction SIL function "@$s5repro1fyyAA1SCF".
 for 'f(_:)' (at repro.swift:2:1)
6.	While verifying SIL function "@$s5repro1fyyAA1SCF".
 for 'f(_:)' (at repro.swift:2:1)
 #0 llvm::sys::PrintStackTrace(llvm::raw_ostream&, int)
 #1 llvm::sys::RunSignalHandlers()
 #2 SignalHandler(int, __siginfo*, void*)
 #3 0x000000018f0ca144
 #4 0x000000018a100960
 #5 0x000000018a194480
 #6 swift::verificationFailure(llvm::Twine const&, swift::SILInstruction const*, llvm::function_ref<void (swift::SILPrintContext&)>)
 #7 (anonymous namespace)::SILVerifierBase<(anonymous namespace)::SILVerifier>::visitInitExistentialRefInst(swift::InitExistentialRefInst*)
 #8 (anonymous namespace)::SILVerifier::visitSILBasicBlock(swift::SILBasicBlock*)
 #9 swift::SILFunction::verify(swift::CalleeCache*, swift::DominanceInfo*, bool, bool) const
#10 swift::Lowering::SILGenModule::postEmitFunction(swift::SILDeclRef, swift::SILFunction*)
#11 swift::Lowering::SILGenModule::emitFunctionDefinition(swift::SILDeclRef, swift::SILFunction*)
#12 swift::Lowering::SILGenModule::emitOrDelayFunction(swift::SILDeclRef)
#13 swift::Lowering::SILGenModule::emitFunction(swift::FuncDecl*)
#14 swift::Lowering::SILGenModule::emitSourceFile(swift::SourceFile*)
#15 swift::ASTLoweringRequest::evaluate(swift::Evaluator&, swift::ASTLoweringDescriptor) const
```

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/86530#issuecomment-7924356414 on 2026-12-21.

Approved by Coen: 2026-12-21 ("file all nine after final check they meet the toolchain-issue criteria as well as the swiftlang criteria to file. Make sure there is no duplicate issue already filed.")

