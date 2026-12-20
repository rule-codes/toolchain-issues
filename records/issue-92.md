# Record of issue #92: Region checker gives up on a sending closure with an isolated parameter

The full text of the issue before it was cut to what is wanted, found, decided and done (20 December 2026 sweep of long issues).

Reproducer: https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-region-isolation-sending-closure-isolated-parameter

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

The failing process is `swift-frontend`, in the region-based isolation checker (the diagnostic group is `RegionIsolation`). It reproduces from the command line with one file, outside Xcode and outside SwiftPM.

### Upstream action

_No response_

### Crash signature

```text
error: pattern that the region-based isolation checker does not understand how to check. Please file a bug
```

It is a diagnostic, not a crash. `issue-reduce` was not on this machine, so this is the compiler's line and not that tool's output.

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| xcode-27.2 | Apple Swift version 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1) | reproduces |
| 6.4.x-snapshot-2026-12-04 | Apple Swift version 6.4.4-dev (LLVM ad5c4aa04712db9, Swift 404910cc822d57a) | reproduces |
| main-snapshot-2026-12-01 | Apple Swift version 6.5-dev (LLVM 9e684932cf5fb40, Swift 1771fb2de72dd1b) | reproduces |

All on macOS 27.2, arm64.

### Regression range

Not bisected. No toolchain in the matrix passes.

### Duplicate search

Run on 7 December 2026:

```sh
gh search issues --repo swiftlang/swift "pattern that the region-based isolation checker does not understand" "isolated" "sending" --limit 12
gh search issues --repo swiftlang/swift "sending closure isolated parameter region" --limit 8
```

The first gave twelve issues with the same message for other patterns, among them swiftlang/swift#79435, #76205, #76005, #75861 (`async let` with an `AsyncSequence`), #88912 (`TaskGroup.addTask { @MainActor in … }`) and #80368 (global isolation against parameter isolation). Only the titles were read, not the bodies. The second gave nothing. `gh search prs` was not run.

Verdict: none found by title for a `sending` closure with an `isolated` parameter; the bodies of #79435, #76205 and #80368 still have to be read before this is called new.

### Minimal reproduction

```swift
enum Failure: Error { case stopped }
struct Descriptor: ~Copyable, Sendable { let raw: Int32 }

actor Loop {
    var count = 0
    func step(_ descriptor: borrowing Descriptor) async throws(Failure) { count += 1 }

    nonisolated(nonsending) func run<Value, Thrown: Error>(
        _ body: sending (isolated Loop) async throws(Thrown) -> sending Value
    ) async throws(Thrown) -> sending Value {
        try await body(self)
    }
}

func use(_ loop: Loop, _ descriptor: borrowing Descriptor) async throws(Failure) -> Int {
    var result = 0
    result = try await loop.run { (loop: isolated Loop) async throws(Failure) -> Int in
        var total = 0
        for _ in 0..<3 {
            try await loop.step(descriptor)
            total += 1
        }
        return total
    }
    return result
}
```

```sh
swiftc -swift-version 6 -enable-upcoming-feature NonisolatedNonsendingByDefault -parse-as-library -emit-sil -o /dev/null repro.swift
```

### Reproduces on

main-snapshot-2026-12-01

### Reduction record

Reduced by hand from a probe that lends an actor to a body (rule-codes/Issues#132); not by `issue-reduce`, and not reduced to a fixed point. No ingredient was tested one by one, so the typed throws, the loop, the borrowed noncopyable capture and the assignment to `result` may not all be needed.

A second, smaller program gives a plain refusal in place of the "file a bug" message, on the same three toolchains. It may be the same fault or intended behaviour:

```swift
actor Loop {
    var count = 0

    nonisolated(nonsending) func run<Value, Thrown: Error>(
        _ body: sending (isolated Loop) async throws(Thrown) -> sending Value
    ) async throws(Thrown) -> sending Value {
        try await body(self)
    }
}

func use(_ loop: Loop) async -> Int {
    await loop.run { loop in loop.count }
}
```

```text
error: sending value of non-Sendable type '@noescape @async @callee_guaranteed @substituted <τ_0_0, τ_0_1> (@sil_isolated @guaranteed Loop) -> (@sil_sending @out τ_0_1, @error_indirect τ_0_0) for <Never, Int>' risks causing data races
note: Passing 'loop'-isolated value of non-Sendable type … as a 'sending' parameter to instance method 'run'
```

The closure captures nothing, so it is treated as isolated to its own `isolated` parameter. Two spellings compile and do the same work: `_ body: @Sendable (isolated Loop) async throws(Thrown) -> sending Value`, and an isolated method `func perform(_ body: sending () async throws(Thrown) -> sending Value)`.

No independent review yet.

### Upstream draft

_No response_

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [ ] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [ ] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

_No response_



---
_Generated by [Claude Code](https://claude.ai/code)_