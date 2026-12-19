// swift-tools-version: 6.4

import PackageDescription

// A package that takes Buffer Linked as list takes it: as a dependency, with the trait Linked, and memory with these traits.
let package = Package(
    name: "consumer",
    dependencies: [
        .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: ["Linked"]),
        .package(url: "https://github.com/rule-codes/memory", branch: "main", traits: ["Lock", "Map", "Shared", "Cursor"]),
    ],
    targets: [
        .target(name: "Consumer", dependencies: [.product(name: "Buffer Linked", package: "buffer")])
    ]
)
