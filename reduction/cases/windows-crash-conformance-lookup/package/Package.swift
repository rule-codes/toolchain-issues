// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "conformance-lookup",
    targets: [
        .target(name: "A"),
        .target(name: "B", dependencies: ["A"]),
    ],
    swiftLanguageModes: [.v6]
)
