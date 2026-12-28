# Record of issue #76: SwiftPM's default build system: a no-op build costs several times native, and plans again under -v

The full text of the issue before it was cut to what is wanted, found, decided and done (28 December 2026, job 11124).

Reproducer: [swift-issue-spm-swiftbuild-noop-planning-cost](https://github.com/rule-codes/toolchain-issues/tree/main/swift-issue-spm-swiftbuild-noop-planning-cost).

**Found.** A no-op `swift build` with the default build system (Swift Build) costs several times what `--build-system native` costs on the same package graph. The time is spent in SwiftPM's graph loading and "Planning build", not in the compiler. With `-v` the default build system never reuses its build description: every verbose no-op plans again. Once, the first no-op right after a full build compiled every manifest again with the environment unchanged; the next no-op compiled none.

**Where it fires.** Not run on 3 December 2026. The earlier record of 22 November 2026 says, with Apple Swift 6.4.2 (Xcode 27.2) on macOS 27.2 arm64:
- A graph of 161 pinned packages and 554 targets, `swift build -c release --product <exe>`: no-op 39 s (23 s user) with the default build system, 6 s with native. The verbose log spends the time in "Planning build" over about 4,300 "Explicit dependency" lines.
- The motion stack of rule-codes, 198 pinned packages, the same command: no-op 11.5 to 12.1 s default, 4.9 to 6.7 s native. A one-file change adds 1 s; compile and link alone take 1.4 s. `--disable-automatic-resolution` and `--skip-update` change nothing.
- With `-v`, every no-op planned again: 23 to 27 s on the 198-package graph.
- The first no-op after a full build compiled 188 manifests (125 s). This is not record #50: the environment did not change.


**Workaround in use.** rule-codes/package-manager replays the last build's commands for a changed target and for the product's link.

**Upstream.** Not filed: it needs a reproduction without rule-codes packages. No matching swiftlang/swift-package-manager issue was found on 3 December 2026.

### Owner

swiftlang/swift-package-manager (the default build system, Swift Build)

### Why this owner

The time is SwiftPM's (graph loading and build planning), and `--build-system native` on the same graph does not spend it.

### Next step for a reproduction

A generated graph of about 150 local packages; time two no-op builds with each build system, with and without `-v`.

### Upstream, checked 25 December 2026

swiftlang/swift-build#1111 is related; that it is the same fault is not established. On the generated 150-package graph a no-op `swift build` still takes 6 to 9 s by default against about 0.4 s with `--build-system native`, and `SWIFT_DETERMINISTIC_HASHING=1`, which a commenter on #1111 found to cut their no-op from 60 s to 10 s, changes little here.

Run on Linux x86_64: Swift 6.4.4, and the 6.5.x and main snapshots of 2026-12-11.

### Threshold, 26 December 2026

The reproducer fires when a no-op build takes more than 3 times native (it was 5). The macOS runner measures less than Linux and Windows: 5.1x on 21 December ([job 156408587033](https://github.com/rule-codes/toolchain-issues/actions/runs/50688014904/job/156408587033)), 4.1x on 26 December ([job 160579802315](https://github.com/rule-codes/toolchain-issues/actions/runs/51936593798/job/160579802315): native 2.97 s, default 12.17 s), which left the leg red with the fault still there. Linux and Windows measure 16x to 20x.

### Upstream, reviewed 27 December 2026

**Settled by profile: the same fault in part.** `perf` on a no-op build of the generated graph of 150 packages, with the manifest cache warm (one profile per toolchain):

| | 6.4.4 | 6.5.x snapshot | main snapshot |
|---|---|---|---|
| Swift Build computing the target dependency graph | 36% | 37% | 35% |
| Swift Build evaluating settings after that | 12% | under 1% | under 1% |
| SwiftPM loading the package graph and writing the PIF | 14% | 17% | 17% |
| Swift Build running the empty build (llbuild) | 6% | 7% | 7% |
| Not assigned (on 6.4.4 about half of it is Swift Build reading its specification files) | 32% | 38% | 39% |

The first row is the fault of swiftlang/swift-build#1111: `TargetBuildGraph` is computed again for every build, almost all of it settings evaluation, although the build description is then loaded from disk. It is the largest single part, about 3.5 s of 9 s on 6.4.4. The rest is not in that report.

Wall time of a no-op on 6.4.4: 150 packages 9 s against 0.55 s native, 300 packages 18 s against 0.53 s. The graph's share is 35% at 300 packages as well.

Two corrections, on 6.4.4 on Linux:

- A repeated no-op with `-v` costs no more than one without (8.7 to 9.8 s against 8.8 to 9.3 s). It prints the planning lines, but the graph is computed again either way.
- The first build with `-v` after builds without it compiles every manifest again, with the environment unchanged: 20 s against 9 s, and the rows of the manifest cache go from 151 to 302. The next one compiles none. So `-v` has its own entries in the manifest cache. This probably explains the no-op recorded above that compiled every manifest once; whether that one was the first with `-v` is not recorded.

Run on Linux x86_64 with Swift 6.4.4 and the 6.5.x and main snapshots of 2026-12-11, the newest swift.org listed on that day. Nothing was posted upstream.

---
_Generated by [Claude Code](https://claude.ai/code)_
