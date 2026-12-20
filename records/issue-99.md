# Record of issue #99: Region checker accepts a closure that returns its inout sending parameter as a generic sending result

The full text of the issue before it was cut to what is wanted, found, decided and done (20 December 2026 sweep of long issues).

Reproducer: [swift-issue-region-isolation-closure-returns-inout-sending](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-region-isolation-closure-returns-inout-sending)

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

The fault is a missing diagnostic of `swift-frontend`'s region-based isolation checker (diagnostic group `RegionIsolation`). It reproduces from the command line with one file that imports nothing, outside Xcode and outside SwiftPM.

### Upstream action

Do not file (fixed on main, a duplicate that needs nothing, or not a toolchain bug)

Upstream has it as swiftlang/swift#81274 ("`Mutex` allows to return the protected `Value` instance without reinitialization", open) and swiftlang/swift#85636 (open). A comment on #81274 says swiftlang/swift#88884 fixes it. The main snapshot in the matrix diagnoses it, as a warning in language mode 6. The 6.4.x snapshot of 4 December 2026 does not. Coen decided on 10 December 2026 that no cherry-pick request is made.

### Crash signature

There is no crash and no diagnostic: the compiler accepts a program it should refuse, and exits with 0. `issue-reduce` was not run.

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| xcode-27.2 | Apple Swift version 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1) | reproduces: no diagnostic, exit 0 |
| 6.4.2-RELEASE | Apple Swift version 6.4.2 (swift-6.4.2-RELEASE) | reproduces: no diagnostic, exit 0 |
| 6.4.x-snapshot-2026-12-04 | Apple Swift version 6.4.4-dev (LLVM ad5c4aa04712db9, Swift 404910cc822d57a) | reproduces: no diagnostic, exit 0 |
| main-snapshot-2026-12-01 | Apple Swift version 6.5-dev (LLVM 9e684932cf5fb40, Swift 1771fb2de72dd1b) | diagnosed as a warning, exit 0: `'inout sending' parameter '$0' cannot be returned; this will be an error in a future Swift language mode [#RegionIsolation]` |

All on macOS 27.2, arm64.

### Regression range

Not bisected here. A comment on swiftlang/swift#81274 says that Swift 6.0 diagnosed the case and 6.1 did not; I did not check that.

### Duplicate search

Run on 10 December 2026:

```sh
gh search issues --repo swiftlang/swift "inout sending closure returned" --limit 12
gh search issues --repo swiftlang/swift "inout sending parameter cannot be returned" --limit 12
gh search issues --repo swiftlang/swift "Mutex withLock non-Sendable escape" --limit 12
gh search issues --repo swiftlang/swift "inout sending" "closure" --limit 15
gh search prs --repo swiftlang/swift "inout sending closure" --limit 10
```

The first three gave nothing. The fourth gave swiftlang/swift#81274 and #85636, whose bodies and comments I read: both are this fault, and #85636's only comment calls it a possible duplicate of #81274. The pull-request search gave nothing related; I did not read swiftlang/swift#88884 itself.

Verdict: a duplicate of swiftlang/swift#81274.

### Minimal reproduction

```swift
final class Client { var count = 0 }

func lend<Result>(
    _ value: inout sending Client,
    _ body: (inout sending Client) -> sending Result
) -> sending Result {
    body(&value)
}

func alias(_ value: inout sending Client) -> sending Client {
    lend(&value) { $0 }
}

func race() async {
    var mine = Client()
    let theirs = alias(&mine)
    async let other: Void = { theirs.count += 1 }()
    mine.count += 1
    await other
}
```

```sh
swiftc -swift-version 6 -parse-as-library -emit-sil -o /dev/null repro.swift
```

Expected: an error at `{ $0 }`. The closure returns its `inout sending` parameter as a `sending` result and leaves the parameter in place, so `mine` and `theirs` are one instance that the checker holds for two disconnected values. `race()` then mutates it from two tasks.

`-emit-sil` matters: the region checker runs after type checking, so `-typecheck` says nothing.

### Reproduces on

6.4.x-snapshot-2026-12-04

### Reduction record

Reduced by hand, not by `issue-reduce`, and not to a fixed point. It was found as `Mutex<Client?>.withLock { $0 }` in a `Sendable` class, during research on rule-codes/Issues#161; `lend` above has the shape of `Mutex.withLock` without the import.

Two controls, on all four toolchains, are refused with `error: 'inout sending' parameter 'value' cannot be returned [#RegionIsolation]`:

```swift
// The same return without a closure.
func alias(_ value: inout sending Client) -> sending Client {
    value
}
```

```swift
// A named function passed to `lend` in place of the closure: the error is in the named function.
func same(_ value: inout sending Client) -> sending Client { value }
```

So the gap is the closure whose result type is the generic `Result`, which agrees with the upstream comment "inout sending being returned as a sending result that is generic". I did not test a closure against a non-generic result type.

What it means for our code: a lock that takes a `sending` value does not, on Swift 6.4, stop a closure from handing that value out. A type that owns such a lock must lend the value and never return it.

No independent review yet.

### Upstream draft

_No response_

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [ ] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

_No response_
