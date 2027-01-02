# Record of issue #30: Program crashes at run time when a conformance is conditional on a same-type requirement to a noncopyable type

## Text of the issue before it was cut (1 January 2027)

Reproducer: [`swift-issue-noncopyable-sametype-conditional-conformance`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-noncopyable-sametype-conditional-conformance)

**Found.** `Gen<A: ~Copyable>` conforms to `P` through `extension Gen: P where A == Pool`, where `Pool` is `~Copyable`. A generic struct `W<S: P>` holds a `Gen<Pool>`. The program compiles cleanly, but it crashes at runtime with SIGSEGV (signal 11) when it uses the `W<Gen<Pool>>` value. The folder says the compiled reproducer dies on signal 11 on 6.3.3-RELEASE and on Apple Swift 6.4 (verified 2026-07-30). On Windows the harness counts a negative NTSTATUS exit code, such as 0xC0000005, as the crash.

**Where it fires.** The folder does not limit the bug to a platform. The test expects it everywhere (`when: { true }`). In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS, Windows) passed, so the reproducer was compiled and run and the bug fired on each of them.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

#### Owner

swiftlang/swift

#### Why this owner

The compiled program crashes in code that `swift-frontend` generates for the conditional conformance, or in the Swift runtime when it resolves that conformance. The folder does not say which of the two.

#### Minimal reproduction

```swift
#if canImport(Darwin)
    import func Darwin.fflush
    import var Darwin.stdout
#elseif canImport(Glibc)
    import func Glibc.fflush
    import var Glibc.stdout
#elseif canImport(ucrt)
    import func ucrt.fflush
    import func ucrt.__acrt_iob_func
    let stdout = __acrt_iob_func(1)
#endif

protocol P {}
struct Pool: ~Copyable {}
struct Gen<A: ~Copyable> {}
extension Gen: P where A == Pool {}
struct W<S: P> {
    var s: S
    var c: Int { 42 }
}
func say(_ s: String) {
    print(s)
    fflush(stdout)
}
let w = W<Gen<Pool>>(s: .init())
say("constructed")
say("c = \(w.c)")
```

```sh
swiftc reproducer.swift -o reproducer && ./reproducer
```

## Report

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

Observed: one file, no import; the compiler accepts it and the program fails in the runtime metadata lookup. Inferred: the fault is in what the compiler emits for the conditional conformance or in how the runtime reads it; both are in swiftlang/swift.

### Upstream action

New issue

### Crash signature

```
crashed: yes
phase: Program ended by signal 11
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

Ubuntu 24.04 x86_64, run 2027-01-01 with the reproduction below (6.5.x and main are assertion builds, 6.4.4 is not).

### Regression range

Not known: no older release was run.

### Duplicate search

Searched swiftlang/swift on 2027-01-01, open and closed, issues and pull requests, with `gh api -X GET search/issues` and `is:issue` or `is:pr`: word searches, the equivalent of

- `gh search issues <terms> --repo swiftlang/swift`
- `gh search prs <terms> --repo swiftlang/swift`

Terms: `conditional conformance noncopyable same-type requirement crash`; `same-type requirement noncopyable conditional conformance crash`.

Read and set aside: swiftlang/swift#71688 (a standard-library adoption pull request). No other match.

Verdict: no duplicate found. File a new issue.

### Minimal reproduction

```swift
struct X: ~Copyable {}
struct G<A: ~Copyable> {}
extension G: Error where A == X {}
print(Result<X, G<X>>.self)
```

```sh
swiftc r.swift -o r && ./r
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a program with a user protocol, a pool type and a generic struct with a computed property (the folder's reproducer).
- `issue-reduce 30e.swift -- swiftc {} -o d.bin '&&' ./d.bin` on 6.4.4: `Reduced 112 → 112 bytes (4 lines) in 0 steps, 18 runs, 1 passes (last pass kept nothing: fixed point)`.
- By hand: `Result` and `Error` replace a user protocol and a generic struct. A copyable `X`, an unconditional conformance, discarding the metatype, or printing `G<X>.self` each stop the crash.
- Independent review: reproduced on main-snapshot-2026-12-11 from the draft alone, on Linux x86_64, 2027-01-01, in a second round; nothing could be removed. The first round removed a declaration, the second corrected what 6.4.4 prints.

### Upstream draft

**Title:** Program crashes at run time when a conformance is conditional on a same-type requirement to a noncopyable type

### Description
`G<A: ~Copyable>` conforms to `Error` only `where A == X`, and `X` is `~Copyable`. `Result<X, G<X>>` requires that conformance. The program compiles without diagnostics; at run time the metadata lookup fails (`failed type lookup ... does not conform to protocol`) and using the metatype crashes with a segmentation fault.

### Reproduction
```swift
struct X: ~Copyable {}
struct G<A: ~Copyable> {}
extension G: Error where A == X {}
print(Result<X, G<X>>.self)
```

```sh
swiftc r.swift -o r && ./r
```

### Stack dump
```
failed type lookup for Swift.Result<r.X, r.G<r.X>>: subject type q_ does not conform to protocol Error
failed type lookup for Swift.Result<r.X, r.G<r.X>>.Type: subject type q_ does not conform to protocol Error
Segmentation fault
```

### Expected behavior
The program prints the type name and exits with status 0.

### Environment
```
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: x86_64-unknown-linux-gnu
Build config: +assertions
```
Ubuntu 24.04, x86_64. This is the main snapshot of 2026-12-11.

### Additional information
- The same on the 6.5.x snapshot of 2026-12-11. Swift 6.4.4 crashes too, without printing the `failed type lookup` message.
- A user protocol and a generic type that requires it (`struct W<S: P>`) fail the same way as `Error` and `Result`.
- Writing `where A == X, A: ~Copyable` explicitly changes nothing.

An AI agent drafted this report.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed. A filing needs Coen's explicit yes.
