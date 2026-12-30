# Record of issue #209: Double(String) stops the program on some long decimals

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

One call of the standard library's `Double(String)`. The stack ends in `slowDecimalToBinary` and `divideMPbyMP` of `stdlib/public/core/FloatingPointFromString.swift`.

### Upstream action

Do not file (fixed on main, a duplicate that needs nothing, or not a toolchain bug)

### Crash signature

`issue-reduce` was not run. The program prints `Swift/FloatingPointFromString.swift:1211: Assertion failed` and ends with signal 4.

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
| main-snapshot-2026-12-11 | Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | does not reproduce |

Linux x86_64 (Ubuntu 24.04), run 2026-12-30 with `swiftc -O`.

### Regression range

Not known: no older release was run.

### Duplicate search

One web search on 2026-12-30 for the file name, the function and the assertion text found no Swift issue. The owner's repository was not searched.

Verdict: not judged.

### Minimal reproduction

```swift
print(Double("90999388888188888800000000000000000000000000.00000000000000") as Any)
```

```sh
swiftc -O repro.swift -o repro && ./repro
```

### Reproduces on

6.4.4
