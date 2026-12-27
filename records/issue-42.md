# Record of issue #42: SILGen crashes reading a property-wrapped stored property of a ~Copyable generic type

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-silgen-property-wrapper-noncopyable-member`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-silgen-property-wrapper-noncopyable-member)

**Found.** A `~Copyable` generic struct `Box<Value: ~Copyable>` has a stored property wrapped by a `~Copyable` property wrapper whose `wrappedValue` has a `_read` and a `_modify` accessor. Reading that property (`_ = box.value`) crashes the compiler in SILGen. The stack dump says `While silgen emitFunction`.

**Where it fires.** The folder gives no toolchain versions for the crash. The test expects the bug on every platform (`when: { true }`), and records a failure with no verdict if the compiler fails without the marker or runs past 600 seconds. On all four CI legs (Linux release, Linux nightly, macOS and Windows) the compiler crashed with the marker and the test passed. So the bug fires on release compilers and on the main snapshot.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

The Swift frontend crashes in SILGen while it emits a function that reads the wrapped property.

### Upstream action

Comment on an existing open issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: yes
phase: While silgen emitFunction SIL function
frame 0: getBaseAccessKind
frame 1: SILGenLValue::visitMemberRefExpr
frame 2: swift::Lowering::SILGenFunction::emitLValue
frame 3: RValueEmitter::visitMemberRefExpr
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
Posted by `issue-check 42 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64. 6.4.4 is a release toolchain without assertions.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift property wrapper noncopyable SILGen`: #91473 open ~Escapable non-copyable property-wrapped parameter: "copy of noncopyable typed value. This is a compiler bug."; #81624 open Compiler crash when using Noncopyable type as property wrapper wrappedvalue; #88986 open [UnderscoreOwned] @_owned consuming get on generic ~Copyable enum rejected as 'consumed when borrowed by non-Escapable type'
- `gh search prs --repo swiftlang/swift property wrapper noncopyable SILGen`: #95483 closed [6.5] [lifedep] LocalVariableUtils: handle partial-assignment from the move-checker

Verdict of 27 December 2026: a duplicate of swiftlang/swift#91226 (see the end of this record). The verdict of 21 December was: no duplicate. #81624 is a ~Copyable property-wrapper wrappedValue, not a property-wrapped stored property of a ~Copyable generic type; #91473 is a ~Escapable parameter. New issue.

### Minimal reproduction

```swift
struct X: ~Copyable {}
@propertyWrapper
struct W: ~Copyable { var wrappedValue: X }
struct B: ~Copyable { @W var x: X }
func f(b: borrowing B) { _ = b.x }
```

```sh
swiftc -emit-silgen repro.swift -o /dev/null
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 155 → 155 bytes (5 lines) in 3 steps, 42 runs, 2 passes (last pass kept nothing: fixed point), 17 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient, so that file is kept.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove: a Copyable `X`, a wrapped `Int`, or no read each make it compile. All tested claims held.

### Upstream draft

Not to be filed as a new issue: superseded by the review of 27 December 2026 at the end of this record.

**Title:** SILGen crashes in `getBaseAccessKind` when reading a property-wrapped `~Copyable` stored property

### Description
A `~Copyable` struct has a stored property wrapped by a `~Copyable` property wrapper whose wrapped value is `~Copyable`. Reading that property crashes the compiler in SILGen with a segmentation fault. The crash is in `getBaseAccessKind`, which calls `getSelfAccessKind()` on an accessor of the wrapped property that does not exist. Related: https://github.com/swiftlang/swift/issues/81624 has the same kind of crash for a local wrapped variable, on a different path (`requiresBackDeploymentThunk` through `emitUsingAccessor`); no report found shows the member form.

### Reproduction
```swift
struct X: ~Copyable {}
@propertyWrapper
struct W: ~Copyable { var wrappedValue: X }
struct B: ~Copyable { @W var x: X }
func f(b: borrowing B) { _ = b.x }
```

```sh
swiftc -emit-silgen repro.swift -o /dev/null
```

### Stack dump
```
Stack dump:
1.	Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request ASTLoweringRequest(Lowering AST to SIL for file "repro.swift")
4.	While silgen visitDecl 'f(b:)' (at repro.swift:5:1)
5.	While silgen emitFunction SIL function "@$s4null1f1byAA1BV_tF".
 for 'f(b:)' (at repro.swift:5:1)
 #0 llvm::sys::PrintStackTrace(llvm::raw_ostream&, int)
 #1 llvm::sys::RunSignalHandlers()
 #2 SignalHandler(int, __siginfo*, void*)
 #3 0x000000018f0ca144
 #4 getBaseAccessKind(swift::Lowering::SILGenModule&, swift::AbstractStorageDecl*, swift::Lowering::SGFAccessKind, swift::AccessStrategy, swift::CanType, bool)
 #5 getBaseAccessKind(swift::Lowering::SILGenModule&, swift::AbstractStorageDecl*, swift::Lowering::SGFAccessKind, swift::AccessStrategy, swift::CanType, bool)
 #6 SILGenLValue::visitMemberRefExpr(swift::MemberRefExpr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions)
 #7 swift::Lowering::SILGenFunction::emitLValue(swift::Expr*, swift::Lowering::SGFAccessKind, swift::Lowering::LValueOptions)
 #8 (anonymous namespace)::RValueEmitter::visitMemberRefExpr(swift::MemberRefExpr*, swift::Lowering::SGFContext)
 #9 swift::Lowering::SILGenFunction::emitIgnoredExpr(swift::Expr*)
#10 (anonymous namespace)::RValueEmitter::visitAssignExpr(swift::AssignExpr*, swift::Lowering::SGFContext)
#11 swift::Lowering::SILGenFunction::emitIgnoredExpr(swift::Expr*)
#12 (anonymous namespace)::StmtEmitter::visitBraceStmt(swift::BraceStmt*)
#13 swift::Lowering::SILGenFunction::emitStmt(swift::Stmt*)
#14 swift::Lowering::SILGenFunction::emitFunction(swift::FuncDecl*)
#15 swift::Lowering::SILGenModule::emitFunctionDefinition(swift::SILDeclRef, swift::SILFunction*)
```

### Expected behavior
The file compiles, or the read is rejected with a normal diagnostic.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```
macOS 27.2, arm64.

### Additional information
What the failure needs:
- The wrapped type must be `~Copyable`. With `struct X {}` (Copyable) it compiles. In a generic form, `Box<Value: ~Copyable>` with a Copyable `Value` compiles, and a wrapped `Int` compiles.
- The read must be there. Without `_ = b.x` it compiles. A read inside a method of `B` (`func f() { _ = x }`) crashes too.
- A `wrappedValue` with only a `_read` accessor, or with `_read` and `_modify`, crashes too.
- Generics, initializers and access modifiers are not needed.

Toolchains checked earlier (Ubuntu 24.04 x86_64, 3 December 2026):
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: segmentation fault as above.
- swift-6.4.3-RELEASE, Ubuntu x86_64: the same segmentation fault with the same top frames.
- Swift 6.4.3 (assertions) on Windows, Apple Swift 6.4.2 on macOS: crash in SILGen (`While silgen emitFunction`), with a larger generic form of this code.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed.

### Upstream, reviewed 27 December 2026

**Settled: the same fault as swiftlang/swift#91226.** In a debugger, on 6.4.4 and on main, both forms crash at the same instruction, `FuncDecl::getSelfAccessKind()` called on a null accessor by `getBaseAccessKind`. On main the last accessor asked for before the crash is the getter in both. The source of main agrees: a `lazy` or property-wrapped property is read through its synthesized getter, but for a `~Copyable` value the getter is not one of the opaque accessors, so `getOpaqueAccessor` returns null, and `getBaseAccessKind` uses it unchecked. The wrapped type must be `~Copyable`; a Copyable one compiles.

The open fix for that report (pull request 94777) only rejects `lazy`; property wrappers go through another function, so this record would stay after it.

The earlier duplicate verdict was wrong on a second point: a comment of 28 January 2026 on swiftlang/swift issue 81624 already describes this member form. That report's own form, a wrapped local variable, asks for the same getter and crashes on the same null accessor one step later (`requiresBackDeploymentThunk`).

So this is not a new issue upstream. What the report lacks is one sentence: the property-wrapper form fails for the same reason and the open fix does not cover it.

Run on Linux x86_64 with Swift 6.4.4 and the 6.5.x and main snapshots of 2026-12-11, the newest swift.org listed on that day. Nothing was posted upstream.
