# Reporting a toolchain bug upstream

A suspected bug in the Swift toolchain, SwiftPM, swift-format, swift-syntax, swift-foundation or Xcode is opened here first, with the "Toolchain bug" form, which applies `upstream-candidate`. `issue-check` alone grants `upstream-ready` and `upstream-filed`. A filing needs no yes of Coen's once its draft has passed a stress test (section 5), and it says that an agent drafted it. This page covers only what the tool can't judge. For everything else, run the tool: each finding says what is missing and how to supply it.

The issue is for a person: what was found, what is wanted, what was decided and when it is done. The form's fields stand in `records/issue-<N>.md`, under the same headings. Run the tool at the root of the checkout: a field that the issue fills itself wins over the record's.

```sh
swift build --package-path Tooling        # builds issue-reduce and issue-check
issue-check <N>                           # every field the next label demands
issue-check <N> --run                     # the same, then runs the reproduction
```

## 1. Route: whose bug is it?

Decide the owner first, from what failed rather than where it was noticed. Record the rule and its evidence in **Why this owner**.

| The failure | Owner |
|---|---|
| `swift-frontend` crashes, asserts, gives a wrong diagnostic or miscompiles; a standard-library, runtime or SourceKit defect | swiftlang/swift |
| `swift build`, `swift test` or `swift package` (resolution, manifests, planning, plugins), reproduced with the SwiftPM command-line tools | swiftlang/swift-package-manager |
| swift-format is wrong although the syntax tree it receives is right | swiftlang/swift-format |
| The syntax tree itself is wrong (check with a five-line SwiftParser program) | swiftlang/swift-syntax |
| A FoundationEssentials or FoundationInternationalization type is wrong, and it reproduces with swift-foundation itself | swiftlang/swift-foundation |
| Another part of Foundation on Linux or Windows is wrong (`NSNumber`, `UserDefaults`, `JSONSerialization`) | swiftlang/swift-corelibs-foundation |
| Dispatch on Linux or Windows is wrong, the event loop below Swift concurrency included | swiftlang/swift-corelibs-libdispatch |
| The testing library itself is wrong: its macros' expansion, its runner or its report | swiftlang/swift-testing |
| `swift build` is wrong only with `--build-system swiftbuild`, and the settings SwiftPM hands over are right | swiftlang/swift-build |
| It reproduces only with Xcode: `xcodebuild`, Xcode's toolchain but not the open-source one of the same version, an Apple SDK framework, devices, simulators, SDK back-deployment | Feedback Assistant |
| The toolchain is right: a correct diagnostic, undefined behaviour in our code, a stale build product | Our own code: fix it here |

Two tests settle most cases:

- **Open source.** Run it on the swiftly toolchain of Xcode's version. If it reproduces there, the bug is swiftlang's. If only Xcode's toolchain fails, it is Apple's.
- **Language.** Before calling a rejection a compiler bug, find the rule in the language reference or an Evolution proposal that makes the code valid.

## 2. Signature, reduction, matrix

```sh
issue-reduce in.swift --signature -- xcrun swiftc -O -wmo -c {} -o /dev/null
issue-reduce all.swift --frames 5 -o reduced.swift -- xcrun swiftc -module-name M -parse-as-library -O -wmo -c {} -o /dev/null
issue-check <N> --matrix <release>,<6.x.x-snapshot-…>,<main-snapshot-…> --post
```

- Reproduce from the original sources, never from a quoted log. Vary one build setting at a time and keep only those the failure needs.
- Take the signature on the toolchain you name in **Reproduces on**. A wrong-diagnostic bug adds `--require "<text>"`. A bug that shows only when the compiled program runs has the command `swiftc repro.swift -o repro && ./repro`, with the `&&` quoted for `issue-reduce`: the program prints what `--require` asks for, or is ended by a signal, which the signature then names. A Windows signature has no frame names, so it always adds a `--require`.
- The reducer only deletes and simplifies. Finish by hand: move bodies to top level, replace parameters with literals, rename everything to short neutral names, and re-run the reducer after each change. Record an A/B result for every ingredient that's left.
- The matrix is the table `issue-check --matrix … --post` posts on the issue. A `windows-` row needs a run on Windows. If the bug passes on main, bisect between main snapshots to find the fix, and then the most you can file is a cherry-pick request. If an older release passes, bisect the regression the same way.

## 3. Duplicates and draft

Search the owner's repository, open and closed, for issues and pull requests: use the failing function, the phase, the assertion text and the API. An open duplicate turns the filing into a comment that adds what it lacks. A closed one sends you back to the matrix. If the latest main snapshot still fails (a fix that was reverted, or one that missed this case), the filing is a request to reopen that issue: one comment with the matrix, the minimal reproduction and what shows the fix is not on main. The draft uses the owner's own template headings and stands alone: no machine-local paths, no "available on request", no rule.codes context.

## 4. Independent review

Give a fresh agent only the draft. It must reproduce the bug in an empty directory on the stated toolchain, then try to make it smaller. If it succeeds, take the smaller version, re-run the matrix and give the new draft to a new reviewer. Stop when a reviewer can't remove any *ingredient*: a declaration, field, call, attribute, cast, argument or flag. A respelling that removes nothing is adopted if it's shorter, but needs no further round.

## 5. Gate, stress test, file

Run `issue-check <N> --run` and add `upstream-ready` once it passes.

Then stress-test the draft. It says in one plain sentence that an agent drafted it (`An agent drafted this report.`) and nowhere that a person wrote it. Give a fresh agent only the draft and let it attack it against the posting requirements of this page and of the swiftlang repository it goes to: its issue template, its CONTRIBUTING and any policy on contributions, read that day. The one requirement set aside is that a person writes it. Check again that no open or closed report covers it, that it reproduces on the newest test version and that the owner is right. Repair what fails and test again. A draft that changes after its test is tested again.

Record each result in the record's **Filing record** on its own line, `Stress test: <YYYY-MM-DD>, <who>, passed` or `failed`, with the reason after it. The newest line counts. Once it says `passed`, file the draft exactly as written, add the link to the **Filing record** in the same step, then add `upstream-filed`. A filing approved before 2 January 2027 holds `Approved by Coen: <date>` instead and stays valid.

## Workarounds in someone else's package

A pull request to a third-party package needs the record and Coen's explicit yes for that one pull request; a stress test does not replace it. It also qualifies only if the maintainers would want it without our compiler bug, because it is clearer, safer, faster or more correct. Show their test suite passing on every platform they support, from a fork (forking also needs Coen's yes). Use their pull-request template, and search their history for earlier discussion of the code. If it doesn't qualify, record the workaround on our issue and post nothing.

## What the gate can't check

The gate can't tell whether the routing argument is sound, whether the duplicate verdict is right, whether the reviewer was really independent, or whether the stress test was done as section 5 says. Those rest on the record being honest, so every claim in it says whether it was observed (with the command) or inferred (and from what).
