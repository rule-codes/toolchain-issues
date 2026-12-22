// swift-tools-version: 6.4

import PackageDescription

// The where-file of rule-codes/buffer's Buffer Linked over one module that holds only the declarations it names.
let settings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableExperimentalFeature("Lifetimes"),
    .strictMemorySafety(),
]

let package = Package(
    name: "standalone",
    targets: [
        .target(name: "Base", swiftSettings: settings),
        .target(name: "Linked", dependencies: ["Base"], swiftSettings: settings),
    ]
)
