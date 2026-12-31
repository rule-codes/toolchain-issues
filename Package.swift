// swift-tools-version: 6.4

import Foundation
import PackageDescription

// Every swift-issue-<topic>/ folder listed below becomes a test target, <topic>-Tests, built
// from its Tests/ folder, and, when Sources/Reproducer/ holds Swift sources, an
// executable target, <topic>-Repro. Files other than .swift files in those two folders are
// inputs the harness compiles out of process, so they're excluded from the
// build. A folder that doesn't have the layout fails here or in `issue-check
// --layout`; its record is the issue named in its ISSUE file.

let root = URL(fileURLWithPath: Context.packageDirectory)
let files = FileManager.default

@MainActor
func excluded(_ path: String) -> [String] {
    let entries = (try? files.contentsOfDirectory(atPath: root.appendingPathComponent(path).path)) ?? []
    return entries.filter { !$0.hasSuffix(".swift") }.sorted()
}

// The folders, listed so the manifest text changes when one is added or removed:
// SwiftPM caches a manifest by its text, so a listing from the file system would
// go stale. `issue-check --layout` fails when this list and the folders differ.
let folders = [
    "swift-issue-ast-dump-json-synthesized-codable-enum",
    "swift-issue-ast-verifier-member-attribute-macro-enum-case",
    "swift-issue-astscope-member-attribute-macro-overlapping-scopes",
    "swift-issue-async-uint128-argument-aarch64-linux",
    "swift-issue-borrowing-class-to-anyobject-conversion",
    "swift-issue-conditional-extension-typealias-name-capture",
    "swift-issue-copypropagation-noncopyable-observer-leak",
    "swift-issue-copytoborrow-cross-module-actor-state-miscompile",
    "swift-issue-coro-split-merged-swifterror-store",
    "swift-issue-cross-import-overlay-off-by-default",
    "swift-issue-debuginfo-closure-type-conditional-retroactive-conformance",
    "swift-issue-debuginfo-implicit-typealias-conditional-extension",
    "swift-issue-debuginfo-integer-generic-above-uint32",
    "swift-issue-debuginfo-typealias-parent-retroactive-conformance",
    "swift-issue-embedded-mandatory-optimizations-abstract-conformance",
    "swift-issue-embedded-onone-outlined-destroy-enum-payload-noncopyable-deinit",
    "swift-issue-embedded-remove-metatype-arguments-delegating-init",
    "swift-issue-embedded-specialized-witness-table-emitted-twice",
    "swift-issue-embedded-specialized-witness-table-stdlib-associated-conformance",
    "swift-issue-embedded-top-level-await-missing-concurrency-module-abort",
    "swift-issue-extension-table-uint16-datalength-overflow",
    "swift-issue-generic-enum-member-quadratic-code",
    "swift-issue-guard-case-noncopyable-enum-continuation-release",
    "swift-issue-irgen-apply-argument-thin-function-large-struct",
    "swift-issue-irgen-embedded-generic-actor-executor-deleted-witness",
    "swift-issue-irgen-enum-payload-size-offset-truncated",
    "swift-issue-irgen-null-type-nested-typed-throws",
    "swift-issue-irgen-task-closure-typed-throws-nontrivial-error",
    "swift-issue-irgen-typed-throws-closure-untyped-parameter",
    "swift-issue-isolated-parameter-guard-let-capture-executor",
    "swift-issue-keypath-dynamic-member-chain-root-assertion",
    "swift-issue-lifetime-tsan-modify-escapable-base",
    "swift-issue-linux-link-defaults-to-gold",
    "swift-issue-loadable-by-address-thin-function-large-struct",
    "swift-issue-macro-conformance-public-import-accounting",
    "swift-issue-macro-conformance-protocol-public-import-accounting",
    "swift-issue-macro-extension-conformance-inherited-secondary-file",
    "swift-issue-macro-extension-conformance-private-outer-type",
    "swift-issue-mangler-verify-deep-generic-type-abort",
    "swift-issue-memory-lifetime-consuming-get-protocol-extension",
    "swift-issue-move-checker-generic-indirect-case-consuming-parameter",
    "swift-issue-move-checker-let-field-consuming-self-copy",
    "swift-issue-moved-debug-info-propagator-loop",
    "swift-issue-nested-ambiguity-failed-to-produce-diagnostic",
    "swift-issue-noncopyable-assoctype-never-bodyless-witness",
    "swift-issue-noncopyable-assoctype-second-protocol-bodyless-witness",
    "swift-issue-noncopyable-existential-associated-type-closure-copy",
    "swift-issue-noncopyable-extension-member-mangling-collision",
    "swift-issue-noncopyable-get-requirement-borrow",
    "swift-issue-noncopyable-internal-deinit-type-metadata-release-link",
    "swift-issue-noncopyable-rawlayout-trailing-field-llvm-abort",
    "swift-issue-noncopyable-sametype-conditional-conformance",
    "swift-issue-noncopyable-sequence-conformance",
    "swift-issue-ownership-uniqueness-check-inside-borrow",
    "swift-issue-pack-typealias-output-member-on-constructed-value",
    "swift-issue-pointer-arithmetic-linux-miscompile",
    "swift-issue-protocol-typealias-parent-noncanonical",
    "swift-issue-rawlayout-noncopyable-extension-rejection",
    "swift-issue-region-isolation-closure-returns-inout-sending",
    "swift-issue-region-isolation-sending-closure-isolated-parameter",
    "swift-issue-runtime-demangle-deep-generic-type-stack-overflow",
    "swift-issue-runtime-generic-sending-closure-task-dealloc",
    "swift-issue-runtime-main-executor-enqueue-hook-uncalled",
    "swift-issue-runtime-nested-conditional-copyable-exponential-check",
    "swift-issue-runtime-value-generic-nested-generic-metadata",
    "swift-issue-sendnonsendable-iife-borrowing-init-crash",
    "swift-issue-sil-verifier-error-debug-value-async-typed-throws-call",
    "swift-issue-silgen-borrowed-base-modify-through-read",
    "swift-issue-silgen-closure-result-span-key-path-enable-testing",
    "swift-issue-silgen-embedded-top-level-await-null-main-actor",
    "swift-issue-silgen-macro-member-enum-ill-typed-closure",
    "swift-issue-silgen-opaque-type-doubling-underlying-type-substitution",
    "swift-issue-silgen-pack-expansion-tuple-argument",
    "swift-issue-silgen-pack-tuple-result-passed-to-closure",
    "swift-issue-silgen-property-wrapper-noncopyable-member",
    "swift-issue-silgen-sendable-typed-throws-closure-cast",
    "swift-issue-silgen-term-verification-primary-associated-type-noncopyable",
    "swift-issue-silgen-typed-throws-generic-error-closure-context-archetype",
    "swift-issue-silgencleanup-nested-closure-borrowing-noncopyable",
    "swift-issue-sillinker-borrowed-protocol-default-shared-coroutine-abort",
    "swift-issue-span-of-throwing-temporary-cleanup-dominance",
    "swift-issue-spm-branch-dependency-new-trait-stale-revision",
    "swift-issue-spm-dotted-test-target-runner-linux",
    "swift-issue-spm-identity-conflict-exponential-graph-loading",
    "swift-issue-spm-implied-trait-conditional-dependency",
    "swift-issue-spm-manifest-cache-environment-recompile",
    "swift-issue-spm-plugin-package-cycle-crash",
    "swift-issue-spm-swiftbuild-dynamic-product-reexport-link",
    "swift-issue-spm-swiftbuild-noop-planning-cost",
    "swift-issue-spm-swiftbuild-toolset-flags-reach-host-macro",
    "swift-issue-spm-swiftbuild-triple-arm64e-ignored",
    "swift-issue-spm-windows-native-toolset-swift-flags-dropped",
    "swift-issue-static-exclusivity-library-evolution-noncopyable-span",
    "swift-issue-strict-memory-safety-property-wrapper-unsafe-fixit",
    "swift-issue-string-equality-tibetan-canonical-equivalence",
    "swift-issue-swift-format-shorthand-drops-module-selector",
    "swift-issue-swiftlint-redundant-nil-coalescing-double-optional",
    "swift-issue-swiftlint-synthesized-initializer-fix-beyond-lint",
    "swift-issue-testing-foundation-overlay-package-system-module",
    "swift-issue-testing-suite-in-generic-type-or-protocol",
    "swift-issue-testing-xunit-name-unescaped",
    "swift-issue-typecheck-dynamic-member-optional-recursion",
    "swift-issue-typecheck-failed-to-produce-diagnostic-optional-closure-result",
    "swift-issue-typed-throws-autoclosure-never-inference",
    "swift-issue-typed-throws-catch-clause-error-conversion",
    "swift-issue-typed-throws-expect-async-private-error-thunk",
    "swift-issue-typed-throws-expect-method-reference-argument",
    "swift-issue-typeresolution-unbound-outer-generic-alias-crash",
    "swift-issue-unbound-generic-typealias-member-lookup",
    "swift-issue-wasm-module-hash-data-segment",
    "swift-issue-windows-isexecutablefile-missing-file",
    "swift-issue-windows-string-init-regexparser-ambiguity",
]

let targets: [Target] = folders.flatMap { folder -> [Target] in
    var result: [Target] = [
        .testTarget(
            name: "\(folder)-Tests",
            path: "\(folder)/Tests",
            exclude: excluded("\(folder)/Tests")
        )
    ]
    let reproducer = "\(folder)/Sources/Reproducer"
    let sources = (try? files.contentsOfDirectory(atPath: root.appendingPathComponent(reproducer).path)) ?? []
    if sources.contains(where: { $0.hasSuffix(".swift") }) {
        result.append(
            .executableTarget(
                name: "\(folder)-Repro",
                path: reproducer,
                exclude: excluded(reproducer)
            )
        )
    }
    return result
}

let package = Package(
    name: "toolchain-issues",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    targets: targets,
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
