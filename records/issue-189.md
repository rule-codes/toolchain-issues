# Record of issue #189: index(_:offsetBy:limitedBy:) of String.UTF8View and UTF16View stops the program near Int.max

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

One file, no import, only `String.UTF8View`. The sum that overflows is in `stdlib/public/core/StringUTF8View.swift`.

### Upstream action

New issue

### Crash signature

```
crashed: yes
phase: While running user code
frame 0: llvm::orc::runAsMain
frame 1: swift::SwiftJIT::runMain
frame 2: swift::RunImmediately
frame 3: processCommandLineAndRunImmediately
```

The interpreter names only its own frames, so the signature is wide; the program is one expression, and the debugger's stack in the draft shows where it stops. Compiled with `swiftc`, it stops with exit status 133 (SIGTRAP) at `-Onone` and `-O` on all three toolchains, each with its own library.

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

Terms, each as an issue search, a pull request search or both: `UTF8View limitedBy overflow`; `UTF8View limitedBy`; `UTF8View offsetBy overflow`; `UTF16View limitedBy`; `UTF16View overflow`; `limitedBy overflow`; `index offsetBy limitedBy crash`; `Substring prefix Int.max`; `prefix Int.max`.

Read and set aside: swiftlang/swift#52856 (a question about `limitedBy: endIndex`), #56272 (`formIndex` on conditionally bidirectional collections), #55295 (lazy `prefix`), pull requests 62859 and 32451 (encoding marks, `removeFirst`). None is about an overflow.

Verdict: no duplicate, open or closed. File a new issue.

### Minimal reproduction

```swift
print("abc".utf8.dropFirst().prefix(Int.max).count)
```

```sh
swift repro.swift
```

### Reproduces on

6.4.4

### Reduction record

- Start: `print("abc".utf8.dropFirst(1).prefix(Int.max).count)`.
- `issue-reduce repro.swift -- swiftly run swift {} +6.4.4`: `Reduced 53 → 52 bytes (1 lines) in 2 steps, 14 runs, 2 passes (last pass kept nothing: fixed point)`.
- `utf16` in place of `utf8` stops too. `unicodeScalars`, the `String` itself and an `Array` in its place give 2.
- Independent review: reproduced on 6.4.4 and main-snapshot-2026-12-11 from the draft alone, on macOS arm64, 2026-12-28. No ingredient of the reproduction could be removed. Its corrections to the text are adopted; the reproduction is unchanged. It offered the direct call as a second program.
- Seen on Linux x86_64 with 6.4.4 as well, by the first report.

### Upstream draft

**Title:** String.UTF8View and UTF16View index(_:offsetBy:limitedBy:) traps on overflow instead of returning nil

### Description
`index(_ i:offsetBy n:limitedBy limit:)` of `String.UTF8View` traps when the encoded offset of `i` plus `n` overflows `Int`. When `limit` is at or after `i`, it should return `nil`: the result would be beyond `limit`.

`prefix(_:)` and `dropFirst(_:)` call this method, so they trap too. On a `Substring.UTF8View` that starts at offset `k` in its base string, they trap for every argument above `Int.max - k`. The documentation of `prefix(_:)` says that a maximum length above the number of elements gives all the elements. A parser that passes an unchecked length from its input to `prefix` can be stopped by that input.

In `StringUTF8View.swift`, `let result = iOffset + n` is computed before the limit is checked.

`String.UTF16View` traps for the same arguments. In `StringUTF16View.swift` the overflow is in the limit check itself: `limitOffset < iOffset + n`.

`String`, `String.UnicodeScalarView` and `Array` give the right result.

### Reproduction
```swift
print("abc".utf8.dropFirst().prefix(Int.max).count)
```

```sh
swift repro.swift
```
It stops with a trap. Compiled with `swiftc`, it gives no message.

### Stack dump
Compiled with `swiftc -g`, in the debugger, with the standard library of the main snapshot:

```
stop reason = EXC_BREAKPOINT
frame #0: libswiftCore.dylib`Substring.UTF8View.index(_:offsetBy:limitedBy:) + 252
frame #1: libswiftCore.dylib`protocol witness for Collection.index(_:offsetBy:limitedBy:) in conformance Substring.UTF8View + 44
frame #2: libswiftCore.dylib`Collection.prefix(_:) + 816
frame #3: `main at repro.swift:1:30
```

Excerpt of what `swift repro.swift` prints:

```
3.	While running user code "repro.swift"
 #8 llvm::orc::runAsMain(int (*)(int, char**), ...)
 #9 swift::SwiftJIT::runMain(...)
#10 swift::RunImmediately(swift::CompilerInstance&, ...)
#11 processCommandLineAndRunImmediately(swift::CompilerInstance&, ...)
```

### Expected behavior
It prints `2`.

### Environment
```
Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5)
Target: arm64-apple-macosx27.3.0
```
This is the main snapshot of 2026-12-11, on macOS 27.3.1, arm64. The same with Swift 6.4.4 and with the 6.5.x snapshot of 2026-12-11 (Swift 6.5-dev). `swift repro.swift` uses the standard library of macOS; compiled with `swiftc` and run with the standard library of each of the three toolchains, the result is the same.

### Additional information
The method traps in the same way when it is called directly:

```swift
let v = "abc".utf8
print(v.index(v.endIndex, offsetBy: Int.max, limitedBy: v.endIndex) as Any)  // expected: nil
```

I have a fix with a test and can open a pull request: compare `n` with the difference between the offsets of `limit` and `i`, which cannot overflow. Nothing changes when `limit` is on the other side of `i`. I built the standard library from the sources of the 2026-12-11 main snapshot: both views trap without the fix and return the right result with it.

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Filed as https://github.com/swiftlang/swift/issues/95872 on 2026-12-28, exactly as drafted. No pull request is open. The fix is ready as a patch against swiftlang/swift main (6228f6664b2), with a test: [issue-189.patch](issue-189.patch).

Approved by Coen: 2026-12-28 ("file 189 and 80")

### Facts for the pull request

The description is Coen's to write, in his own words. What is known:

- Cause: both views added the distance to the offset before they checked the limit. `UTF16View._foreignIndex` already compares distances; the fix does the same in both methods.
- Only a positive distance could overflow. `prefix(.max)` on a view that starts after offset 0 is the everyday way to reach it.
- A distance that overflows while the limit lies behind the index still traps.
- `UTF8View`'s method is inlinable: an app gets that half of the fix when it is compiled again. `UTF16View`'s half comes with the standard library.
- The test is a file of its own, because `REQUIRES: stdlib_6_6_runtime` skips a whole file. An `#available` guard does not keep it off an older system library while 6.6 has no OS version.
- Run on macOS arm64, with the standard library built from the 2026-12-11 main snapshot: the new test passes with the fix and crashes without it, with `-Onone` and `-O`; four faults put into the comparison on purpose each fail it, in both views; the 36 existing tests of `StringIndex.swift` pass, with a stand-in for `StdlibUnittest`.
- Speed: `prefix(_:)` on a substring's UTF-8 view about 1 to 2% slower in a loop that does nothing else; the UTF-16 view and a direct call are unchanged. Exported symbols are the same.
- Not run: Swift's own test suite and `lit`, its benchmarks, Linux, Windows, 32-bit.
