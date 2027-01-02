# Record of issue #48: `swift test` on Linux crashes with "could not find test bundle path" when a test target's name contains a dot

## Text of the issue before it was cut (1 January 2027)

Reproducer: [`swift-issue-spm-dotted-test-target-runner-linux`](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-spm-dotted-test-target-runner-linux)

**Found.** A package has a library target `A` and a test target named `A.T`, with one Swift Testing test. On Linux, `swift test` with SwiftPM's default build system fails with `could not find test bundle path`, so the test never runs. The folder says `swift test --build-system native` works.

**Where it fires.** The folder says the defect is in SwiftPM's test discovery on Linux and that `swift test` passes elsewhere; it gives no toolchain versions. The test expects the bug only on Linux (`#if os(Linux)`); on other platforms it expects `swift test` to pass. On Linux release (6.4.3) and Linux nightly (main snapshot) `swift test` failed with the message and the test passed, so the bug fires on both. On macOS and Windows `swift test` passed and the test passed, as the folder expects.

**Toolchains of that CI run** (read from its logs): Linux release, Swift 6.4.3 without assertions; Windows, Swift 6.4.3 with assertions; macOS, Apple Swift 6.4.2 without assertions; Linux nightly, Swift 6.5-dev with assertions.

**Upstream.** The folder names no upstream report, as the folder's comments say; not checked again on 2 December 2026.

#### Owner

swiftlang/swift-package-manager

#### Why this owner

`swift test` fails in SwiftPM itself, while its default build system looks for the test runner it built for the dotted test target.

#### Minimal reproduction

Files under `Sources/Reproducer/Fixture/`, staged as a package:

- `Package.swift.txt` (staged as `Package.swift`): `// swift-tools-version:6.0`, with `Package(name: "A", targets: [.target(name: "A"), .testTarget(name: "A.T", dependencies: ["A"])])`.
- `A.swift.txt` (staged as `Sources/A/A.swift`): `public let a = 1`.
- `T.swift.txt` (staged as `Tests/A.T/T.swift`): `import Testing`, `import A`, `@Test func t() { #expect(a == 1) }`.

The harness runs, in the staged package:

```sh
swift test
```

## Report

### Owner

swiftlang/swift-package-manager

### Why this owner

`swift test` itself stops in `SPMBuildCore/BuiltTestProduct.swift` with the default build system; `--build-system native` does not.

### Upstream action

New issue

### Crash signature

```
crashed: yes
requires: could not find test bundle path from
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

Searched swiftlang/swift-package-manager on 2027-01-01, open and closed, issues and pull requests, with `gh api -X GET search/issues` and `is:issue` or `is:pr`: word searches, the equivalent of

- `gh search issues <terms> --repo swiftlang/swift-package-manager`
- `gh search prs <terms> --repo swiftlang/swift-package-manager`

Terms: `"could not find test bundle path"`; `test target dot test-runner Linux`.

No match.

Verdict: no duplicate found. File a new issue.

### Minimal reproduction

A package of two files.

`Package.swift`:

```
// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "A", targets: [.testTarget(name: "A.T")])
```

`Tests/A.T/T.swift`: empty.

```sh
swift test
```

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Start: a library `A` and a test target `A.T` with one test.
- `issue-reduce` does not apply to a package; reduced by hand to a fixed point: no library, no dependency, an empty test file. A target `AT` passes.
- Independent review: reproduced on main-snapshot-2026-12-11 from the draft alone, on Linux x86_64, 2027-01-01, in a second round; nothing could be removed. It corrected the title.

### Upstream draft

**Title:** `swift test` on Linux crashes with "could not find test bundle path" when a test target's name contains a dot

### Description
With the default build system, `swift test` on Linux crashes with `could not find test bundle path` when a test target's name contains a dot, such as `A.T`. No test can run.

An AI agent drafted this report.

### Expected behavior
`swift test` succeeds.

### Actual behavior
```
SPMBuildCore/BuiltTestProduct.swift:50: Fatal error: could not find test bundle path from '<package>/.build/out/Products/Debug-linux-x86_64/A.T-test-runner'
```
and the process ends on a signal (exit status 132).

### Steps to reproduce
Package.swift:

```
// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "A", targets: [.testTarget(name: "A.T")])
```

Tests/A.T/T.swift: an empty file.

```sh
swift test
```

`swift test --build-system native` does not crash.

### Swift Package Manager version/commit hash
The one in the main snapshot of 2026-12-11. Also in the 6.5.x snapshot of that day and in Swift 6.4.4.

### Swift & OS version
Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5), Ubuntu 24.04, x86_64.

### Readiness

- [x] The reproduction is one command on a package of two files (a SwiftPM report), and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Not filed. A filing needs Coen's explicit yes.
