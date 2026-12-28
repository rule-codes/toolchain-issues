# Record of issue #163: Self.create in a ManagedBuffer subclass allocates the declaring class when optimized

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

Plain `swiftc -O`, one file, no import. The optimizer in swiftlang/swift changes which class is allocated; `-Onone` is correct.

### Upstream action

New issue

### Crash signature

```
crashed: no
requires: allocated: Base
```

Not a crash: a wrong result. Compiled with `swiftc` and run with each toolchain's own library: `-O` prints `allocated: Base`, `-Onone` prints `allocated: Sub`, on all three toolchains.

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

macOS 27.3.1 arm64, run 2026-12-28 with `issue-reduce --matrix` on the reproduction below.

### Regression range

Not known: no older release was run.

### Duplicate search

Searched swiftlang/swift on 2026-12-28, open and closed, issues and pull requests, with `gh api -X GET search/issues` and `is:issue` or `is:pr`: word searches, the equivalent of

- `gh search issues <terms> --repo swiftlang/swift`
- `gh search prs <terms> --repo swiftlang/swift`

Terms, each as an issue search, a pull request search or both: `alloc_ref_dynamic`; `dynamic_self alloc_ref`; `dynamic_self metatype`; `Self.create ManagedBuffer`; `ManagedBuffer create subclass`; `ManagedBuffer wrong dynamic type`; `wrong class allocated optimized`; `DynamicSelfType SILCombine`.

Read and set aside: pull request 95524 (a crash of StackPromotion on `alloc_ref_dynamic` with an archetype), #66800 (the `[stack]` flag), #70585 (the same confusion of a dynamic self type with its static class, in the simplification of `is_same_metatype`; merged in 2024), #62545 and #52384 (other subjects). None is about the class that is allocated.

Verdict: no duplicate, open or closed. File a new issue.

### Minimal reproduction

```swift
class Base: ManagedBuffer<Void, Int> {
    class func make() -> AnyObject { Self.create(minimumCapacity: 1) { _ in } }
}
class Sub: Base {}
print("allocated:", type(of: Sub.make()))
```

```sh
swift -O repro.swift
```

### Reproduces on

6.4.4

### Reduction record

- Start: a generic `Base<V>` with `final class Sub<V, S>: Base<V>` and `unsafeDowncast`.
- By hand: the generics, `final` and the cast are not needed. An ordinary `Sub: Base` fails the same way.
- `issue-reduce repro.swift --require "allocated: Base" -- swiftly run swift -O {} +6.4.4`: `Reduced 182 → 182 bytes (5 lines) in 1 steps, 43 runs, 2 passes (last pass kept nothing: fixed point)`. The verdict text stands in no source line, so a compile error cannot match it.
- `create` or `self.create` in place of `Self.create`: `allocated: Sub`. `Self()` of an ordinary class with a `required init`: correct.
- `-Xllvm -sil-print-all` on main-snapshot-2026-12-11: in `Base.make()`, SILCombine turns `alloc_ref_dynamic` of `metatype $@thick @dynamic_self Base.Type` (through an `upcast`) into `alloc_ref $Base`.
- Independent review: reproduced on 6.4.4 and main-snapshot-2026-12-11 from the draft alone, on macOS arm64, 2026-12-28. No ingredient of the reproduction could be removed. Its corrections to the text are adopted; the reproduction is unchanged. It showed that two passes make the change, each on its own.
- Seen on Linux x86_64 with 6.4.4 as well, by the first report (the generic form; `rule-codes/ownership` met it in `Ownership.Box.Storage`).

### Upstream draft

**Title:** Miscompile with -O: Self.create in a ManagedBuffer subclass allocates the declaring class, not the dynamic Self

### Description
With `-O`, `Self.create(minimumCapacity:makingHeaderWith:)` in a method of a `ManagedBuffer` subclass allocates the class that declares the method, not the class it is called on. The documentation of `create` says that it creates "a new instance of the most-derived class".

The object then has the wrong type: overrides in the subclass are not called, and the `deinit` of the subclass does not run. There is no diagnostic and no crash at that point.

The result is correct with `-Onone`. With `-O` it is correct for `create` and `self.create`, which use the `self` argument and not a `metatype $@dynamic_self` instruction.

SILCombine makes the change in `Base.make()`. Excerpt from `-Xllvm -sil-print-all`, before:

```
%2 = metatype $@thick @dynamic_self Base.Type
%3 = upcast %2 to $@thick ManagedBuffer<(), Int>.Type
%8 = alloc_ref_dynamic [tail_elems $Int * %7] %3, $ManagedBuffer<(), Int>
```

After:

```
%4 = alloc_ref [tail_elems $Int * %3] $Base
%5 = upcast %4 to $ManagedBuffer<(), Int>
```

A `@dynamic_self` metatype can be that of a subclass, so its static class is not enough to replace the instruction.

Two places do this:

- `SILCombiner::visitAllocRefDynamicInst`, which strips `DynamicSelfType`. This is the one that acts in the default pipeline.
- `AllocRefDynamicInst.simplify` in `SimplifyAllocRefDynamic.swift`. With `-Xllvm -sil-disable-pass=sil-combine`, the `simplification` pass makes the same change.

With both passes disabled, the program prints `allocated: Sub`.

### Reproduction
```swift
class Base: ManagedBuffer<Void, Int> {
    class func make() -> AnyObject { Self.create(minimumCapacity: 1) { _ in } }
}
class Sub: Base {}
print("allocated:", type(of: Sub.make()))
```

```sh
swift -O repro.swift
```
It prints `allocated: Base`.

### Expected behavior
It prints `allocated: Sub`, as it does without `-O`.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.3.0
```
This is the main snapshot of 2026-12-11, on macOS 27.3.1, arm64. The same with Swift 6.4.4 and with the 6.5.x snapshot of 2026-12-11 (Swift 6.5-dev).

### Additional information
https://github.com/swiftlang/swift/pull/70585 fixed the same confusion of dynamic and static self types for `is_same_metatype`.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95871 on 2026-12-28, exactly as drafted, after the statements on `deinit` and on the two passes were run again on 6.4.4 and main-snapshot-2026-12-11 and held.

Approved by Coen: 2026-12-28 ("Check, then file 163")
