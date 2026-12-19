// swift-tools-version: 6.4

import PackageDescription

// A package that takes Buffer Linked as list and queue take it: as a dependency, with the trait Linked.
let package = Package(
    name: "consumer",
    dependencies: [
        .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: ["Linked"])
    ],
    targets: [
        .target(name: "Consumer", dependencies: [.product(name: "Buffer Linked", package: "buffer")])
    ]
)
