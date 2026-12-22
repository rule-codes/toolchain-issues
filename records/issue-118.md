# Record of issue #118: swift-frontend loops forever in MovedAsyncVarDebugInfoPropagator

The full text of the issue before it was cut to what is wanted, found, decided and done (22 December 2026).

Reproducer: [swift-issue-moved-debug-info-propagator-loop](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-moved-debug-info-propagator-loop). One file, no packages.

**Cause.** The SIL pass `MovedAsyncVarDebugInfoPropagator` (`sil-moved-async-var-dbginfo-propagator`) does not reach a fixed point. In the original build it loops on `Buffer.Linked._removeBack`, `$s6BufferAAO0A7_LinkedRi_zrlE0B0VAC7Storage27__StoreGenerationalProtocolRzRi_zrlE11_removeBackqd0__SgyAbCRi_zrlE4NodeVyqd0___qd__G7ElementRtzRi_d0__lF` (pass run 194; [run](https://github.com/rule-codes/toolchain-issues/actions/runs/50997028567), the same in both legs). Control on the same stalled command ([run](https://github.com/rule-codes/toolchain-issues/actions/runs/51004383845)): with this pass disabled it ends within a second; with `mandatory-temp-rvalue-elimination` disabled it still hangs.

The pass compares the state of a block with its previous state by `memcmp` over `DebugVarCarryingInst` (6.4.4 source, `MovedAsyncVarDebugInfoPropagator.cpp`). That goes wrong in two ways:

- **Every platform:** two "undef" states that name different instructions count as different, and follow each other around a loop in the function. This is how upstream describes the bug.
- **Windows only:** `DebugVarCarryingInst` holds a pointer, a `uint8_t` and a 56-bit `uintptr_t` bit-field. The Microsoft layout gives it 24 bytes with padding, the Itanium layout 16 without (checked with clang for both targets). So `memcmp` also reads uninitialized bytes. That this is what loops in `_removeBack` is inferred: the function ends on Linux, and a small file that ends on Linux hangs or ends on Windows by its module name alone ([run](https://github.com/rule-codes/toolchain-issues/actions/runs/51004383845)).

**Fixed upstream** in swiftlang/swift [c5b10c2298](https://github.com/swiftlang/swift/commit/c5b10c22986e4e6ba8b17ff3d9c2771550e48fb8) (9 October 2026), which compares the fields and treats any two undef states as equal. On 22 December 2026 it was on `main` and `release/6.5.x`, and not on `release/6.4.x`.

**Smallest case**, which hangs on Linux with `swiftc -Onone -c`, with or without `-g`:

```swift
func g() async throws {}

func f(_ a: Int?, _ b: Bool) async {
  if var x = a {
    do {
      try await g()
      _ = consume x
    } catch {}
  }
  while b {
    if b {}
  }
}
```

This one ended on Windows; there the folder's second function, over a `~Copyable` value, hangs. The test tries several module names.

### Toolchain matrix

All from one [run](https://github.com/rule-codes/toolchain-issues/actions/runs/51006293359) of the folder.

| Toolchain | Platform | Result |
| --- | --- | --- |
| 6.4.4 | Linux x86_64 | hangs |
| 6.4.4, Xcode 27.3 | macOS, arm64 | hangs |
| 6.4.4 (+assertions) | Windows, x86_64 | hangs |
| 6.6-dev nightly (Swift e1de4d705f1c0d5) | Linux x86_64 | ends |

**Workarounds.** `-Xllvm -sil-disable-pass=sil-moved-async-var-dbginfo-propagator` (tested on the stalled command), or a change to the function. The compiler ignores SIGTERM while it loops: stop it with SIGKILL.

### The original build

The hang needs the packages as they were on 19 December 2026; with those of 22 December it is gone. [windows-consumer-memory-lock-dated](https://github.com/rule-codes/toolchain-issues/tree/main/reduction/cases/windows-consumer-memory-lock-dated) builds them at that date and still hangs.

**Found** in the Windows sweeps of rule-codes/.github (runs 49478592883 and 50442701604, Swift 6.4.3 and 6.4.4, hosted `windows-latest`): the builds of rule-codes/buffer, list and queue stop with no output at `Compiling Buffer_Linked …`; deque's test build stops at the same time. Tracked in rule-codes/Issues#175. On Linux and macOS the same packages build.

**What hangs.** One `swift-frontend -frontend -c` job of module `Buffer_Linked` (rule-codes/buffer, trait `Linked`), with the primaries `Buffer.Linked where S is Store.Generational.`Protocol`, S is ~Copyable.swift` and `Buffer.Linked.Error.swift`. It runs one CPU at 100 % (340 s of CPU in 342 s) and its memory stays at about 20 MB: an infinite loop, not a wait or a crash. The emit-module job of the same module ends normally. Toolchain: Swift 6.4.4 (assertions), `x86_64-unknown-windows-msvc`, `-Onone -g`.

**What the first build needed** (each a Windows build of reduce.yml, Swift 6.4.4, on 19 December). The padding would explain why small changes to the sources made the hang come and go:

| Case | Result |
|---|---|
| buffer 6cf8d8a as the root package, `swift build` and `swift test`, all traits | builds |
| a package that takes buffer (trait `Linked`) and imports `Buffer_Linked` | builds |
| the same, plus memory with trait `Lock` | hangs |
| the same, plus memory with trait `Cursor` | hangs |
| the same, plus memory with trait `Map` (implies `Lock`) | hangs |
| the same, plus memory with trait `Shared` | builds |
| memory `Lock`, buffer's other Buffer Linked files trimmed to the types, the where-file whole | hangs |
| memory `Lock`, the where-file split in two files (its first extension; then `removeAll`, `forEach`, `peek`) | builds |
| list 1fe7b12 or queue 5ffeee9 as the root, buffer unchanged | hangs (4 of 4) |
| list or queue as the root, the where-file split in two, nothing else changed | builds, and `swift test` passes |
| list as the root, any part of the where-file left out | Buffer Linked builds |
| list, `-debug-info-format=codeview` instead of DWARF | hangs |

`Lock` and `Cursor` make Memory re-export more modules (Error; Cursor and Iterator) and add declarations (`Memory.Lock.*`, `Memory.Cursor`); `Shared` re-exports Error too and does not hang, so the re-export of Error alone is not the cause. Linux with a 1 MB main-thread stack does not hang.

**Phase.** The stalled command run again with `-frontend -c` replaced (reduce.yml run 50514046316): `-typecheck` and `-emit-silgen` end at once with exit 0; `-emit-sil`, `-emit-irgen`, `-emit-ir`, `-emit-assembly` and `-c` each still run at 100 % CPU after 240 s. The loop is in the SIL pass pipeline after SILGen (the mandatory and -Onone passes); for this function, on Windows only.

**Workaround** in rule-codes/buffer 3261fcd: the where-file is split in two files, which keeps the same declarations. With it, list and queue build and pass `swift test` on Windows (reduce.yml run 50509700767).

**Wanted:** a 6.4 release with the fix, or our move to 6.5. The most to file upstream is a request to take c5b10c2298 into `release/6.4.x`; that needs Coen's yes. Then close this and delete the folder.
