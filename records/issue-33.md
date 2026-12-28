# Record of issue #33: Compiler asserts "Forming a CanType out of a non-canonical type" for a protocol named via typealias

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-protocol-typealias-parent-noncanonical`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-protocol-typealias-parent-noncanonical)

**Found.** A protocol `P` is nested in an enum `E`, and `typealias A = E`. A function parameter of type `A.P`, an existential of the protocol named through the typealias of its parent, makes the compiler assert: `isActuallyCanonicalOrNull() && "Forming a CanType out of a non-canonical type!"`. On 6.4 assertions builds it fires in IRGen's debug-info mangling and needs `-g`. On main snapshots it fires in the SIL verifier, with or without `-g`. Release toolchains have no assertions and accept the file.

**Where it fires.** The folder says the bug fires wherever the probe can see it, which is on toolchains built with assertions; it names snapshots and the Windows release toolchain. The test expects it when the compiler reports `+assertions` (`when: { Self.hasAssertions }`). In the CI run of 1 December 2026, all four legs passed. On Linux nightly and Windows (both with assertions) the trigger ran and the bug fired. On Linux release and macOS the toolchain has no assertions, so the test passed without a verdict on the bug.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names `swiftlang/swift#86202` as open, and says the bug still fires with `-g` on main after `swiftlang/swift#93790`, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` asserts while it forms a canonical type: in IRGen's debug-info mangling on 6.4, and in the SIL verifier on main.

### Upstream action

Comment on an existing open issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: yes
assertion: (isActuallyCanonicalOrNull() && "Forming a CanType out of a non-canonical type!")
phase: While mangling type for debugger type 'any A.P'
frame 0: swift::Evaluator::getResultUncached<swift::USRGenerationRequest, swift::USRGenerationRequest::OutputType swift::evaluateOrDefault<swift::USRGenerationRequest>(swift::Evaluator&, swift::USRGenerationRequest, swift::USRGenerationRequest::OutputType)::'lambda'()>
frame 1: swift::Mangle::ASTMangler::appendType
frame 2: swift::Mangle::ASTMangler::mangleTypeForDebugger
frame 3: IRGenDebugInfoImpl::getMangledName
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces (asserts: (isActuallyCanonicalOrNull() && "Forming a CanType out of a non-canonical type!")) |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces (asserts: (isActuallyCanonicalOrNull() && "Forming a CanType out of a non-canonical type!")) |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | does not reproduce |
Posted by `issue-check 33 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64. 6.4.4 is a release toolchain without assertions.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift "non-canonical type" typealias`: #86202 open Windows: Compiler crash when mangling existential type for debug info with cross-package protocol extension; #49649 closed; #59705 closed (type-aliased global actor)
- `gh search prs --repo swiftlang/swift "non-canonical type" typealias`: #60680 merged (diagnostics for extending an existential; not this)
- `gh search issues --repo swiftlang/swift "Forming a CanType"`: #86202 open; #56148 open [SR-13751] isActuallyCanonicalOrNull assertion; #49649, #56437, #59705 closed (other shapes)
- `gh search prs --repo swiftlang/swift "Forming a CanType"`: crasher test additions and unrelated fixes only

Verdict: #86202 (open) is the same crash while mangling `any A.P` for debug info. Comment on swiftlang/swift#86202.

### Minimal reproduction

```swift
enum E { protocol P {} }
typealias A = E
func f(_: A.P) {}
```

```sh
swiftc -g -c repro.swift -o repro.o
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 59 → 59 bytes (3 lines) in 2 steps, 21 runs, 2 passes (last pass kept nothing: fixed point), 5 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient, so that file is kept.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove: the typealias and `-g` are needed. All tested claims held.

### Upstream draft

**Title:** Not Windows-only: the same assertion fires on Linux x86_64 with an assertions toolchain and `-g`

### Summary
This issue says only Windows fails. The same assertion fires on Linux with the main snapshot, which is built with assertions. Release toolchains on Linux and macOS do not check the assertion, so they accept the file. The assertion fires in IRGen's debug-info mangling of an existential of a nested protocol named through a typealias of its parent, so it needs `-g`.

### Reproduction
```swift
enum E { protocol P {} }
typealias A = E
func f(_: A.P) {}
```

```sh
swiftc -g -c repro.swift -o repro.o
```

### Expected result
The file compiles.

### Actual result
```
swift-frontend: swift/include/swift/AST/Type.h:396: swift::CanType::CanType(TypeBase *): Assertion `isActuallyCanonicalOrNull() && "Forming a CanType out of a non-canonical type!"' failed.
3.	While evaluating request IRGenRequest(IR Generation for file "repro.swift")
4.	While emitting IR SIL function "@$s5repro1fyyAA1EO1P_pF".
5.	While mangling type for debugger type 'any A.P'
#11 swift::Mangle::ASTMangler::appendType(swift::Type, swift::GenericSignature, swift::ValueDecl const*)
#13 swift::Mangle::ASTMangler::mangleTypeForDebugger(swift::Type, swift::GenericSignature)
#14 IRGenDebugInfoImpl::getMangledName(swift::irgen::DebugTypeInfo)
#15 IRGenDebugInfoImpl::getOrCreateType(swift::irgen::DebugTypeInfo, llvm::DIScope*)
```

### What it needs
- Without `-g`, it compiles on the main snapshot. (An earlier main snapshot also failed without `-g`, in the SIL verifier; that form no longer fires.)
- With `-g` on a release toolchain without assertions, it compiles.

### Toolchain
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: asserts with `-g`; compiles without `-g`.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: compiles, with or without `-g` (no assertions, so no verdict).
- Swift 6.4.3 with assertions, Windows: asserts.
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
Assertion failed: (isActuallyCanonicalOrNull() && "Forming a CanType out of a non-canonical type!"), function CanType, file Type.h, line 396.
Stack dump:
1.	Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request IRGenRequest(IR Generation for file "repro.swift")
4.	While emitting IR SIL function "@$s5repro1fyyAA1EO1P_pF".
 for 'f(_:)' (at repro.swift:3:1)
5.	While mangling type for debugger type 'any A.P'
 #0 llvm::sys::PrintStackTrace(llvm::raw_ostream&, int)
 #1 llvm::sys::RunSignalHandlers()
 #2 SignalHandler(int, __siginfo*, void*)
 #3 0x000000018f0ca144
 #4 0x000000018a100960
 #5 0x000000018a194480
 #6 0x000000018a1936c8
 #7 swift::USRGenerationRequest::OutputType swift::Evaluator::getResultUncached<swift::USRGenerationRequest, swift::USRGenerationRequest::OutputType swift::evaluateOrDefault<swift::USRGenerationRequest>(swift::Evaluator&, swift::USRGenerationRequest, swift::USRGenerationRequest::OutputType)::'lambda'()>(swift::USRGenerationRequest const&, swift::USRGenerationRequest::OutputType swift::evaluateOrDefault<swift::USRGenerationRequest>(swift::Evaluator&, swift::USRGenerationRequest, swift::USRGenerationRequest::OutputType)::'lambda'()) (.cold.1)
 #8 swift::Mangle::ASTMangler::appendType(swift::Type, swift::GenericSignature, swift::ValueDecl const*)
 #9 swift::Mangle::ASTMangler::appendType(swift::Type, swift::GenericSignature, swift::ValueDecl const*)
#10 swift::Mangle::ASTMangler::mangleTypeForDebugger(swift::Type, swift::GenericSignature)
#11 (anonymous namespace)::IRGenDebugInfoImpl::getMangledName(swift::irgen::DebugTypeInfo)
#12 (anonymous namespace)::IRGenDebugInfoImpl::getOrCreateType(swift::irgen::DebugTypeInfo, llvm::DIScope*)
#13 (anonymous namespace)::IRGenDebugInfoImpl::emitVariableDeclaration(swift::irgen::IRBuilder&, llvm::ArrayRef<llvm::Value*>, swift::irgen::DebugTypeInfo, swift::SILDebugVariable, bool, swift::irgen::ArtificialKind, swift::irgen::AddrDbgInstrKind)
#14 swift::irgen::IRGenDebugInfo::emitVariableDeclaration(swift::irgen::IRBuilder&, llvm::ArrayRef<llvm::Value*>, swift::irgen::DebugTypeInfo, swift::SILDebugVariable, bool, swift::irgen::ArtificialKind, swift::irgen::AddrDbgInstrKind)
#15 (anonymous namespace)::IRGenSILFunction::visitDebugValueInst(swift::DebugValueInst*)
```

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/86202#issuecomment-7924357579 on 2026-12-21.

Approved by Coen: 2026-12-21 ("file all nine after final check they meet the toolchain-issue criteria as well as the swiftlang criteria to file. Make sure there is no duplicate issue already filed.")

