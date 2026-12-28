# Record of issue #39: SILGen assertion on a mutating call through a nonmutating _modify whose base is a mutating _read

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-silgen-borrowed-base-modify-through-read`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-silgen-borrowed-base-modify-through-read)

**Found.** The call `ring.next.entry.nop(data: 1)` makes SILGen assert on a compiler with assertions. `next` is a `mutating _read` property of a `~Copyable` struct that yields a `~Copyable, ~Escapable` `Slot`. `entry` is a property of `Slot` with a `_read` and a `nonmutating _modify`, and `nop` is a mutating method on the yielded `Entry`. The harness recognizes the assertion by the text `!e->getType()->is<LValueType>()` or the function name `getLookupExprBaseLValue` in the compiler output. A compiler without assertions compiles the code.

**Where it fires.** The folder says only a toolchain built with assertions shows the bug: snapshots, Linux nightly and Windows releases. The test expects the bug only when `swiftc -frontend -version` reports `+assertions`; elsewhere it expects a clean compile. On Linux nightly (assertions on) the assertion fired and the test passed. On Windows the test passed; the folder says that Windows release builds have assertions, so there the assertion fired. On Linux release and macOS (release compilers without assertions) the code compiled and the test passed without a verdict on the bug.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

The Swift frontend asserts in SILGen while it builds the lvalue for the access chain `ring.next.entry`.

### Upstream action

Comment on an existing open issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: yes
assertion: (!e->getType()->is<LValueType>())
phase: While silgen emitFunction SIL function
frame 0: getPhysicalStorageTypeData
frame 1: SILGenBorrowedBaseVisitor::getLookupExprBaseLValue
frame 2: SILGenBorrowedBaseVisitor::visitMemberRefExpr
frame 3: SILGenBorrowedBaseVisitor::getLookupExprBaseLValue
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces (asserts: (!e->getType()->is<LValueType>())) |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces (asserts: (!e->getType()->is<LValueType>())) |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | does not reproduce |
Posted by `issue-check 39 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64. 6.4.4 is a release toolchain without assertions.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift _modify _read SILGen assertion`: #95223 open `_read` accessor that yields a pack expansion tuple crashes SILGen; #87921 open Assertion failed: `!e->getType()->is<LValueType>()`; #60841 open LinearLifetimeChecker SIL verification found an ownership error in silgen emitConstructor; #78444 open Compiler crash with lifetime issue with latest January trunk snapshots
- `gh search prs --repo swiftlang/swift _modify _read SILGen assertion`: #95209 open [SILGen] Match tuple element l-values with pack expansion patterns; #28216 merged [Typechecker] Fix _modify for properties using a property wrapper

Verdict: #87921 (open) has the same assertion `!e->getType()->is<LValueType>()`. Comment on swiftlang/swift#87921.

### Minimal reproduction

```swift
struct R: ~Copyable { var s: Int { mutating get { 0 } } }
class C { var r = R() }
func g(c: C) { _ = c.r.s.bitWidth }
```

```sh
swiftc -emit-silgen repro.swift -o /dev/null
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 118 → 115 bytes (3 lines) in 3 steps, 37 runs, 2 passes (last pass kept nothing: fixed point), 6 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient, so that file is kept.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove: `~Copyable`, `mutating`, the trailing member and the class are each needed. All tested claims held.

### Upstream draft

**Title:** Smaller trigger: a member access on a `mutating get` of a `~Copyable` value stored in a class

### Summary
The same SILGen assertion fires with a smaller program. The base is a `~Copyable` value stored in a class, and the access reads a member of the result of a `mutating get`. No `_read`, `_modify`, `~Escapable`, lifetimes, pointers or writes are needed. The assertion fires in `SILGenBorrowedBaseVisitor::getLookupExprBaseLValue` while SILGen emits the access.

### Reproduction
```swift
struct R: ~Copyable { var s: Int { mutating get { 0 } } }
class C { var r = R() }
func g(c: C) { _ = c.r.s.bitWidth }
```

```sh
swiftc -emit-silgen repro.swift -o /dev/null
```

### Expected result
The file compiles.

### Actual result
```
swift-frontend: swift/lib/SILGen/SILGenLValue.cpp:3302: LValue SILGenBorrowedBaseVisitor::getLookupExprBaseLValue(LookupExpr *, AccessSemantics, SGFAccessKind, LValueOptions, AccessStrategy &): Assertion `!e->getType()->is<LValueType>()' failed.
4.	While silgen visitDecl 'g(c:)' (at repro.swift:3:1)
#11 SILGenBorrowedBaseVisitor::getLookupExprBaseLValue(...)
#12 SILGenBorrowedBaseVisitor::visitMemberRefExpr(...)
#14 SILGenBorrowedBaseVisitor::getLookupExprBaseLValue(...)
#15 SILGenBorrowedBaseVisitor::visitMemberRefExpr(...)
#17 SILGenLValue::visitRec(...)
#20 swift::Lowering::SILGenFunction::emitLValue(...)
```

### What it needs
- If `R` is copyable, it compiles.
- If the getter is a plain `get` (not `mutating`), it compiles. A `mutating _read` fails the same way.
- If the base is an `inout R` parameter (`r.s.bitWidth`), it compiles. A stored property of an `inout` `~Copyable` struct (`x.r.s.bitWidth`) fails the same way.
- Without the member after `s` (`_ = c.r.s`), it compiles.
- A larger form also fails: a `mutating _read` that yields a `~Copyable, ~Escapable` value, then a property with `_read` and `nonmutating _modify`, then a `mutating` method call (`ring.next.entry.nop(data: 1)` on a class's stored property).

### Toolchain
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: asserts as above. The reproduction in this issue also asserts on this snapshot.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: compiles (no assertions, so no verdict).
- Swift 6.4.3 with assertions, Windows: asserts (seen on the larger form).
- Apple Swift 6.4.2, macOS arm64: compiles (no assertions, so no verdict).

### Environment of this check
Still fails on the main snapshot of 11 December 2026, macOS arm64. `swift -version`:
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```

Stack dump on that snapshot:
```
Assertion failed: (!e->getType()->is<LValueType>()), function getLookupExprBaseLValue, file SILGenLValue.cpp, line 3330.
Stack dump:
1.	Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ASTLoweringRequest(Lowering AST to SIL for file "repro.swift")
4.	While silgen visitDecl 'g(c:)' (at repro.swift:3:1)
5.	While silgen emitFunction SIL function "@$s4null1g1cyAA1CC_tF".
 for 'g(c:)' (at repro.swift:3:1)
 #0 llvm::sys::PrintStackTrace(llvm::raw_ostream&, int)
 #1 llvm::sys::RunSignalHandlers()
 #2 SignalHandler(int, __siginfo*, void*)
 #3 0x000000018f0ca144
 #4 0x000000018a100960
 #5 0x000000018a194480
 #6 0x000000018a1936c8
 #7 getPhysicalStorageTypeData(swift::TypeExpansionContext, swift::Lowering::SILGenModule&, swift::Lowering::SGFAccessKind, swift::AbstractStorageDecl*, swift::SubstitutionMap, swift::CanType) (.cold.2)
 #8 SILGenBorrowedBaseVisitor::getLookupExprBaseLValue(swift::LookupExpr*, swift::AccessSemantics, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions, swift::AccessStrategy&)
 #9 SILGenBorrowedBaseVisitor::visitMemberRefExpr(swift::MemberRefExpr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions)
#10 SILGenBorrowedBaseVisitor::getLookupExprBaseLValue(swift::LookupExpr*, swift::AccessSemantics, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions, swift::AccessStrategy&)
#11 SILGenBorrowedBaseVisitor::visitMemberRefExpr(swift::MemberRefExpr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions)
#12 SILGenLValue::visitRec(swift::Expr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions, swift::Lowering::AbstractionPattern)
#13 SILGenLValue::visitMemberRefExpr(swift::MemberRefExpr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions)
#14 swift::Lowering::SILGenFunction::emitLValue(swift::Expr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions)
#15 (anonymous namespace)::RValueEmitter::visitMemberRefExpr(swift::MemberRefExpr*, swift::Lowering::SGFContext)
```

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/87921#issuecomment-7924356996 on 2026-12-21.

Approved by Coen: 2026-12-21 ("file all nine after final check they meet the toolchain-issue criteria as well as the swiftlang criteria to file. Make sure there is no duplicate issue already filed.")

