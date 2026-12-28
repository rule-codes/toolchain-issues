# Record of issue #27: Mangler gives a ~Copyable body member and a `where Element: Copyable` member the same symbol

The full text of the issue before it was cut to what is wanted, found, decided and done (21 December 2026 sweep of long issues).

Reproducer: [`swift-issue-noncopyable-extension-member-mangling-collision`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-noncopyable-extension-member-mangling-collision)

**Found.** `Tree<Element: ~Copyable>` has a type `Builder` nested in an `extension Tree where Element: ~Copyable`, with `static func build()`. A second `extension Tree.Builder where Element: Copyable` declares another `static func build()`. The type checker accepts the pair as distinct overloads, and `swiftc -typecheck` passes. `swiftc -emit-object` fails with "multiple definitions of symbol" (`'$s…TreeOAARi_zrlE7BuilderO5buildyyFZ'`), because both members mangle to the same name.

**Where it fires.** The folder says the bug still fires on 6.3.3-RELEASE and Apple Swift 6.4 (verified 2026-07-30). The test expects it everywhere (`when: { true }`). In the CI run of 1 December 2026, all four legs (Linux release, Linux nightly, macOS, Windows) passed, so the trigger ran and the bug fired on each of them.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

### Owner

swiftlang/swift

### Why this owner

`swift-frontend` produces two definitions with one mangled name during code generation; the type checker accepts the source.

### Upstream action

New issue

### Crash signature

```text
Signature of in.swift (exit 1):
crashed: no
requires: multiple definitions of symbol
```

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | reproduces |
Posted by `issue-check 27 --matrix main-snapshot-2026-12-11,6.5.x-snapshot-2026-12-11,6.4.4 --post` on 2026-12-21, macOS arm64.

### Regression range

Not bisected.

### Duplicate search

Searched on 2026-12-21, open and closed:

- `gh search issues --repo swiftlang/swift noncopyable mangling same symbol Copyable`: no results
- `gh search prs --repo swiftlang/swift noncopyable mangling same symbol Copyable`: #95483 closed [6.5] [lifedep] LocalVariableUtils: handle partial-assignment from the move-checker; #71688 merged [stdlib] Start adopting noncopyable generics in the stdlib; #71878 merged NCGenerics: New Inverse Mangling 3DS XL
- `gh search issues --repo swiftlang/swift "invalid redeclaration" noncopyable extension`: no results
- `gh search prs --repo swiftlang/swift "invalid redeclaration" noncopyable extension`: no results

Verdict: no duplicate found for a mangling collision between a ~Copyable member and a `where Element: Copyable` member. New issue.

### Minimal reproduction

```swift
enum T<E: ~Copyable> {}
extension T where E: ~Copyable {
    enum B { func f() {} }
}
extension T.B {
    func f() {}
}
```

```sh
swiftc -c repro.swift -o repro.o
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

`issue-reduce repro.swift --jobs 4 --timeout 120 --require 'multiple definitions of symbol' -- swiftly run <command> +main-snapshot-2026-12-11`, 2026-12-21: Reduced 120 → 120 bytes (7 lines) in 3 steps, 28 runs, 2 passes (last pass kept nothing: fixed point), 3 s. The input was the hand-reduced file of the earlier draft; the reducer changed nothing.

Independent review: a fresh agent given only the upstream draft reproduced it on main-snapshot-2026-12-11 (macOS arm64, +assertions) in an empty directory, 2026-12-21. It found nothing to remove (a non-generic outer type makes the type checker report the redeclaration; a different signature for the second `f` compiles). All claims in the draft held.

### Upstream draft

**Title:** "multiple definitions of symbol" for same-named members of a type nested in a `~Copyable`-generic extension and in a plain extension of it

### Description
`T<E: ~Copyable>` has a type `B` nested in `extension T where E: ~Copyable`, with a method `f()`. A second `extension T.B` (which has the default `E: Copyable` requirement) declares another `f()`. The type checker accepts the two methods as distinct overloads, but code generation gives both the same mangled name and fails with "multiple definitions of symbol".

Actual result:
`-typecheck` exits 0. `-c` fails:

```
repro.swift:6:10: error: multiple definitions of symbol '$s5repro1TOAARi_zrlE1BO1fyyF'; please submit a bug report (https://swift.org/contributing/#reporting-bugs)
3 |     enum B { func f() {} }
  |                   `- note: other definition here
6 |     func f() {}
  |          `- error: multiple definitions of symbol '$s5repro1TOAARi_zrlE1BO1fyyF'
```

### Reproduction
```swift
enum T<E: ~Copyable> {}
extension T where E: ~Copyable {
    enum B { func f() {} }
}
extension T.B {
    func f() {}
}
```

```sh
swiftc -c repro.swift -o repro.o
```

### Expected behavior
`swiftc -typecheck repro.swift` passes, so the file should also compile: the two methods get distinct symbols. Otherwise the type checker should report an invalid redeclaration.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.2.0
Build config: +assertions
```
macOS 27.2, arm64.

### Additional information
What the failure needs:
- With `B` declared in the body of `T` (not in an `extension T where E: ~Copyable`), it compiles.
- Without the nested type (two `f()` on `T` itself, one in `extension T where E: Copyable`), it compiles.
- With the first `f()` moved from the body of `B` to an `extension T.B where E: ~Copyable`, it compiles.
- `struct` in place of `enum` still fails. An explicit `where E: Copyable` on the second extension still fails. `static func` collides the same way as an instance method.

Toolchains checked earlier (Ubuntu 24.04 x86_64, 3 December 2026):
- swift-DEVELOPMENT-SNAPSHOT-2026-12-01-a (Swift 6.5-dev, assertions), Ubuntu 24.04 x86_64: fails with the error above.
- swift-6.4.3-RELEASE, Ubuntu 24.04 x86_64: fails with the same error and symbol.
- Swift 6.3.3-RELEASE and Apple Swift 6.4, macOS arm64; Swift 6.4.3, Windows: fails (seen on an equivalent form with `static func build()`).

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95771 on 2026-12-21.

Approved by Coen: 2026-12-21 ("file all nine after final check they meet the toolchain-issue criteria as well as the swiftlang criteria to file. Make sure there is no duplicate issue already filed.")

