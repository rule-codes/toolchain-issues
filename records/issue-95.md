# Record of issue #95: The main-executor enqueue hook is never called on macOS

The full text of the issue before it was cut to what is wanted, found, decided and done (28 December 2026, job 11124).

Reproducer: [`swift-issue-runtime-main-executor-enqueue-hook-uncalled`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-runtime-main-executor-enqueue-hook-uncalled)

The runtime never calls `swift_task_enqueueMainExecutor_hook` on macOS, even though `ConcurrencyHooks.def` declares that hook. The global hook in the same program is called.

```swift
import Darwin
import Synchronization

typealias Original = @convention(c) (UnsafeMutableRawPointer?) -> Void
typealias Hook = @convention(c) (UnsafeMutableRawPointer?, Original?) -> Void

let mainCount = Atomic<Int>(0)
let globalCount = Atomic<Int>(0)

let mainHook: Hook = { job, original in
    mainCount.add(1, ordering: .relaxed)
    original?(job)
}
let globalHook: Hook = { job, original in
    globalCount.add(1, ordering: .relaxed)
    original?(job)
}

func slot(_ name: String) -> UnsafeMutablePointer<Hook?> {
    guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { fatalError("no \(name)") }
    return address.assumingMemoryBound(to: Hook?.self)
}

slot("swift_task_enqueueMainExecutor_hook").pointee = mainHook
slot("swift_task_enqueueGlobal_hook").pointee = globalHook

@MainActor func onMain() {}

for _ in 0..<30 {
    await Task.detached { await onMain() }.value
}
print("main-executor hook calls: \(mainCount.load(ordering: .relaxed)) for 30 hops to the main actor from detached tasks")
print("global hook calls: \(globalCount.load(ordering: .relaxed))")
```

`xcrun swiftc -swift-version 6 -O repro.swift -o repro && ./repro` prints, with Xcode 27.2 (Swift 6.4.2, swiftlang-6.4.2.1.9) on macOS:

```
main-executor hook calls: 0 for 30 hops to the main actor from detached tasks
global hook calls: 60
```

Both symbols are found, and the global hook counts the detached tasks. A hop to the main actor never reaches the main-executor hook. The same result, 0 of 30, came from a test in rule-codes/executor with the main actor's executor counting. Either the main executor no longer enqueues through `swift_task_enqueueMainExecutor`, or the hook is skipped on that path. Neither is documented.

Effect: a test cannot count hops to the main actor through the hook, so rule-codes/executor's `Executor.Hop.Count` leaves the main actor uncounted (rule-codes/Issues#138).

### Toolchain matrix

30 hops to the main actor; "reproduces" means the main-executor hook counted 0 while the global hook counted.

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| Xcode 27.2, macOS arm64 | Apple Swift 6.4.2 (swiftlang-6.4.2.1.9) | reproduces (program above) |
| 6.4.4, macOS arm64 | swift-6.4.4-RELEASE | reproduces (program above, 18 December 2026) |
| 6.4.4, Linux x86_64 | swift-6.4.4-RELEASE | reproduces: main 0, global 60 (22 December 2026) |
| `swift:6.4` image, Linux (CI) | 6.4 release | reproduces: the folder's test records its known issue ([run](https://github.com/rule-codes/toolchain-issues/actions/runs/51015517940)) |
| Xcode 27.3, hosted macOS arm64 | Xcode 27.3's compiler | reproduces: the folder's test records its known issue (22 December 2026, [run](https://github.com/rule-codes/.github/actions/runs/51027364357), [result](https://github.com/rule-codes/.github/tree/macos/results/105)) |
| Windows | | not run |

The bug is not specific to macOS: Linux shows the same counts.

### Upstream, checked 25 December 2026

Reported upstream as swiftlang/swift#63104 (open since January 2023). The 6.5.x and main snapshots of 11 December give the same counts on Linux (main 0, global 60).

Run on Linux x86_64: Swift 6.4.4, and the 6.5.x and main snapshots of 2026-12-11.

### Upstream, reviewed 27 December 2026

A short comment is worth posting: the last version confirmed on the report is Swift 6.0 (January 2025, after a member asked whether it still happens), and it needs a package to run. In one file:

```swift
import Glibc
typealias Original = @convention(c) (UnsafeRawPointer) -> Void
typealias Hook = @convention(c) (UnsafeRawPointer, Original) -> Void
func set(_ name: String, _ hook: Hook) {
    dlsym(nil, name)!.assumingMemoryBound(to: Hook?.self).pointee = hook
}
set("swift_task_enqueueGlobal_hook") { job, original in
    puts("enqueueGlobal")
    original(job)
}
set("swift_task_enqueueMainExecutor_hook") { job, original in
    puts("enqueueMainExecutor")
    original(job)
}
@MainActor func onMain() { puts("on main actor") }
await Task.detached { await onMain() }.value
```

It prints `enqueueGlobal`, `on main actor`, `enqueueGlobal`, and never `enqueueMainExecutor` (5 of 5 runs on each toolchain). A maintainer wrote in January 2025 that custom main executors would make these hooks unnecessary, so a fix is not certain.

Run on Linux x86_64 with Swift 6.4.4 and the 6.5.x and main snapshots of 2026-12-11, the newest swift.org listed on that day. Nothing was posted upstream.

---
_Generated by [Claude Code](https://claude.ai/code)_
