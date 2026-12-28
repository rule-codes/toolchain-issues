# Record of issue #9: Debug info aborts with "Failed to reconstruct type" for an implicit Element typealias

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-debuginfo-implicit-typealias-conditional-extension`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-debuginfo-implicit-typealias-conditional-extension)

**Found.** With `-g`, the compiler aborts with "Failed to reconstruct type" while it emits debug info. The variable's type is the implicit `Element` typealias of a generic struct. That typealias lands in a conditional conformance (`extension S: R where Element == Int`) that is written before an unconditional one (`extension S: Q`). The variable is `let x: S<Int>.Element = 0`.

**Where it fires.** The folder says the failure is an assertion, so only a toolchain built with assertions shows it: snapshots, Linux nightly and Windows releases. Elsewhere the source compiles. The test expects the bug only when `swiftc -frontend -version` prints `+assertions`. In the CI run of 1 December 2026, Linux nightly and Windows passed; both are assertions builds by the folder's account, so the trigger ran and the abort fired there. Linux release and macOS also passed, but they have no assertions, so they give no verdict on the bug.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` hits an assertion while it emits debug info (`-g`) and reconstructs the variable's type.

### Upstream action

New issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: yes
phase: Abort: function getMangledName
frame 0: _ABORT
frame 1: IRGenDebugInfoImpl::getMangledName
frame 2: IRGenDebugInfoImpl::getOrCreateType
frame 3: swift::irgen::IRGenDebugInfo::emitGlobalVariableDeclaration
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | does not reproduce |
Posted by `issue-check 9 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64. 6.4.4 is a release toolchain without assertions.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift "Failed to reconstruct type"`: #94282 open Crash: Failed to reconstruct type for $s5repro1fyys15ContinuousClockVF1SL_VmD; #91392 open Failed to reconstruct type compiling FileHandle#bytes.lines.prefix(1); #64930 open Compiler error: failed to reconstruct type; #87225 open swift-6.2.3-RELEASE Failed to reconstruct type for $s12CoreGraphics7CGFloatV5Value6Lottie0D8ProviderPQzIegyr_D; #77906 open [6.0.2] Failed to reconstruct type for $s6Darwin14POSIXErrorCodeOD; #76788 open [6.0.1] Compiler crashes when attempting to compile Swift Foundation. Failed to reconstruct type.; #95596 closed Assertion "Failed to reconstruct type" in `getMangledName` (IRGenDebugInfo.cpp) for a local type in a function that uses `ContinuousClock`; #53750 open [SR-11349] Crash while running swift build
- `gh search prs --repo swiftlang/swift "Failed to reconstruct type"`: #95702 open AST: Find local types using both debug info and USR manglings; #25263 open Parameterized extensions; #93375 merged [cxx-interop] Fix debug info assertion for namespaced FRTs; #88238 merged [cxx-interop] Fix "Failed to reconstruct type" assertion for `NS_OPTIONS` types; #88497 merged [AST] Fix crash in IRGenDebugInfo when a raw identifier is used for `-module-abi-name`.; #71688 merged [stdlib] Start adopting noncopyable generics in the stdlib; #72045 closed [DNM] Noncopyable toolchain build PR; #78328 merged [DebugInfo] Fix debug info round tripping of types inside functions

Verdict: no duplicate. #94282, #91392, #64930 and #87225 report the same assertion for other types (ContinuousClock, FileHandle lines, CoreGraphics); none has a typealias inferred into a conditional extension. New issue.

### Minimal reproduction

```swift
protocol Q { associatedtype Element }
protocol R { associatedtype Element }
struct S<Element> {}
extension S: R where Element == Int {}
extension S: Q {}
let x: S<Int>.Element = 0
```

```sh
swiftc -g -c repro.swift -o repro.o
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 180 → 180 bytes (6 lines) in 2 steps, 43 runs, 2 passes (last pass kept nothing: fixed point), 12 s. The input was the hand-reduced file of the earlier draft; the reducer removed no ingredient, so that file is kept.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove: each declaration, the condition, the order and the variable are needed. All claims held.

### Upstream draft

**Title:** `-g`: "Failed to reconstruct type" for an inferred associated-type typealias that lands in a conditional conformance

### Description
With `-g`, an assertions build of `swift-frontend` aborts in IRGen while it emits debug info, with "Failed to reconstruct type". The variable's type is `S<Int>.Element`, where `Element` is the typealias that the compiler infers for an associated type. That typealias is put in the conditional extension `extension S: R where Element == Int`, which is written before an unconditional conformance `extension S: Q` with an associated type of the same name. The mangled name cannot be demangled back to the type.

### Reproduction
```swift
protocol Q { associatedtype Element }
protocol R { associatedtype Element }
struct S<Element> {}
extension S: R where Element == Int {}
extension S: Q {}
let x: S<Int>.Element = 0
```

```sh
swiftc -g -c repro.swift -o repro.o
```

### Stack dump
```
Abort: function getMangledName at IRGenDebugInfo.cpp:1165
Failed to reconstruct type for $s5repro1SVAASiRszlE7ElementaySi_GD
Original type:
(type_alias_type decl="repro.(file).S extension.Element"
  (underlying=struct_type decl="Swift.(file).Int")
  (parent=struct_type decl="repro.(file).S@repro.swift:3:8"
    (struct_type decl="Swift.(file).Int")))
Pass '-Xfrontend -disable-round-trip-debug-types' to disable this assertion.
Stack dump:
1.	Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
2.	Compiling with effective version 5.10
3.	While evaluating request IRGenRequest(IR Generation for file "repro.swift")
4.	Abort: function getMangledName at IRGenDebugInfo.cpp:1165
| 	Failed to reconstruct type for $s5repro1SVAASiRszlE7ElementaySi_GD
| 	Original type:
| 	(type_alias_type decl="repro.(file).S extension.Element"
| 	  (underlying=struct_type decl="Swift.(file).Int")
| 	  (parent=struct_type decl="repro.(file).S@repro.swift:3:8"
| 	    (struct_type decl="Swift.(file).Int")))
| 	Please submit a bug report (https://swift.org/contributing/#reporting-bugs) and include the crash backtrace.
| 	Pass '-Xfrontend -disable-round-trip-debug-types' to disable this assertion.
 #0 llvm::sys::PrintStackTrace(llvm::raw_ostream&, int)
 #1 llvm::sys::RunSignalHandlers()
 #2 SignalHandler(int, __siginfo*, void*)
 #3 0x000000018f0ca144
 #4 0x000000018a100960
 #5 0x000000018a194480
 #6 _ABORT(char const*, int, char const*, llvm::function_ref<void (llvm::raw_ostream&)>)
 #7 _ABORT(char const*, int, char const*, llvm::StringRef)
 #8 (anonymous namespace)::IRGenDebugInfoImpl::getMangledName(swift::irgen::DebugTypeInfo)
 #9 (anonymous namespace)::IRGenDebugInfoImpl::getOrCreateType(swift::irgen::DebugTypeInfo, llvm::DIScope*)
#10 swift::irgen::IRGenDebugInfo::emitGlobalVariableDeclaration(llvm::GlobalVariable*, llvm::StringRef, llvm::StringRef, swift::irgen::DebugTypeInfo, bool, std::__1::optional<swift::SILLocation>)
#11 swift::irgen::createVariable(swift::irgen::IRGenModule&, swift::irgen::LinkInfo&, llvm::Type*, swift::irgen::Alignment, swift::irgen::DebugTypeInfo, std::__1::optional<swift::SILLocation>, llvm::StringRef)
#12 swift::irgen::IRGenModule::getAddrOfSILGlobalVariable(swift::SILGlobalVariable*, swift::irgen::TypeInfo const&, swift::ForDefinition_t)
#13 swift::irgen::IRGenModule::emitSILGlobalVariable(swift::SILGlobalVariable*)
#14 swift::irgen::IRGenerator::emitGlobalTopLevel(std::__1::vector<std::__1::basic_string<char, std::__1::char_traits<char>, std::__1::allocator<char>>, std::__1::allocator<std::__1::basic_string<char, std::__1::char_traits<char>, std::__1::allocator<char>>>> const&)
#15 swift::IRGenRequest::evaluate(swift::Evaluator&, swift::IRGenDescriptor) const
```

### Expected behavior
The file compiles, and the debug info type of `x` round-trips.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```
macOS 27.2, arm64.

### Additional information
What the failure needs:
- The unconditional conformance. Without `extension S: Q {}`, or with `Q` empty (no associated type), it compiles.
- The order. With the unconditional extension written first, it compiles.
- A conformance. A plain `extension S {}` in place of `extension S: Q {}` compiles.
- Any condition. `where Element: Equatable` in place of `where Element == Int` still fails.
- A local variable in a function, or the type `S<Int>.Element?`, still fails.
- `-Xfrontend -disable-round-trip-debug-types` avoids the abort, as the message says.

Toolchains checked earlier (Ubuntu 24.04 x86_64, 3 December 2026):
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: aborts as shown.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: no verdict (no assertions); compiles with exit code 0.
- Swift 6.4.3 with assertions, Windows: aborts.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95772 on 2026-12-21.

Approved by Coen: 2026-12-21 ("file all nine after final check they meet the toolchain-issue criteria as well as the swiftlang criteria to file. Make sure there is no duplicate issue already filed.")

