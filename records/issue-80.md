# Record of issue #80: String == returns false for two canonically equivalent Tibetan mark sequences

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

`String`'s `==` is defined by canonical equivalence and is implemented in the standard library (`stdlib/public/core/NFD.swift`). One file, no import.

### Upstream action

New issue

### Crash signature

```
crashed: no
requires: equal: false
```

Not a crash: a wrong result. Each toolchain's own `libswiftCore` gives it too, at `-Onone` and `-O` (compiled with `swiftc`, run with `DYLD_LIBRARY_PATH` set to that toolchain's library folder).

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

Terms, each as an issue search, a pull request search or both: `Tibetan`; `canonical equivalence String`; `NFD normalization`; `U+0F73`; `normalization String equality`; `_NFDNormalizer`; `canonical combining class`; `NFD.swift`.

Read and set aside: swiftlang/swift#50776 (`==` depends on the order of its arguments, closed), #46339 and #43147 (closed), #49247 (identifiers in the compiler). None is about a scalar of combining class 0 that decomposes to non-starters.

Verdict: no duplicate, open or closed. File a new issue.

### Minimal reproduction

```swift
print("equal:", "\u{F39}\u{F73}" == "\u{F39}\u{F71}\u{F72}")
```

```sh
swift repro.swift
```

### Reproduces on

6.4.4

### Reduction record

- Start: `"\u{341}\u{F73}" == "\u{F71}\u{F72}\u{301}"`.
- By hand: the right side is the left with U+0F73 replaced by its own canonical decomposition, so the two sides are equivalent by definition and a wrong reduction cannot pass for the bug.
- `issue-reduce repro.swift --require "equal: false" -- swiftly run swift {} +6.4.4`: `Reduced 61 → 61 bytes (1 lines) in 1 steps, 11 runs, 2 passes (last pass kept nothing: fixed point)`.
- Without the mark before it (`"\u{F73}" == "\u{F71}\u{F72}"`) the result is `true`. A base letter in front does not help: `"\u{F40}\u{F39}\u{F73}" == "\u{F40}\u{F39}\u{F71}\u{F72}"` is `false`.
- Independent review: reproduced on 6.4.4 and main-snapshot-2026-12-11 from the draft alone, on macOS arm64, 2026-12-28. No ingredient of the reproduction could be removed. Its corrections to the text are adopted; the reproduction is unchanged. It found that the mark before must have a class above 129.
- Seen on Linux x86_64 as well, with `"\u{301}\u{F73}"`: 6.4.3, 6.4.4, and the 6.5.x and main snapshots of 2026-12-11 (comments of the issue).

### Upstream draft

**Title:** Canonically equivalent strings compare unequal when U+0F73, U+0F75 or U+0F81 follows a mark of combining class above 129

### Description
Two canonically equivalent strings compare unequal, and their hashes differ, when one of three Tibetan vowel signs follows a combining mark whose class is above 129.

U+0F73 decomposes canonically to U+0F71 U+0F72 (classes 129 and 130). In the reproduction it follows U+0F39 (class 216). Both sides have the canonical decomposition `F71 F72 F39`, but the standard library gives `F39 F71 F72` for the left one.

The cause is in `_NFDNormalizer._resume` (`stdlib/public/core/NFD.swift`). To find the start of a new segment it tests the combining class of a scalar before decomposing it. U+0F73, U+0F75 and U+0F81 have class 0, but their decompositions begin with U+0F71, which has class 129. So the marks already in the buffer are sorted and emitted without them.

These three are the only scalars in Unicode 17.0 that have class 0 and a decomposition that starts with a non-zero class.

### Reproduction
```swift
print("equal:", "\u{F39}\u{F73}" == "\u{F39}\u{F71}\u{F72}")
```

```sh
swift repro.swift
```
It prints `equal: false`.

### Expected behavior
It prints `equal: true`.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.3.0
```
This is the main snapshot of 2026-12-11, on macOS 27.3.1, arm64. The same with Swift 6.4.4 and with the 6.5.x snapshot of 2026-12-11 (Swift 6.5-dev). `swift repro.swift` uses the standard library of macOS; compiled with `swiftc` and run with the standard library of each of the three toolchains, the result is the same.

### Additional information
`NormalizationTest.txt` has each of the three scalars only alone, so the existing tests do not catch this.

I have a fix with a test and can open a pull request: `_resume` no longer starts a segment at these three scalars, which it names. I built the standard library from the sources of the 2026-12-11 main snapshot with and without it. The test compares each scalar with its decomposition after four marks, in several contexts: 81 of 108 comparisons are wrong without the fix, none with it.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95873 on 2026-12-28, exactly as drafted. No pull request is open. The fix is ready as a patch against swiftlang/swift main (6228f6664b2), with a test: [issue-80.patch](issue-80.patch).

Approved by Coen: 2026-12-28 ("file 189 and 80")
