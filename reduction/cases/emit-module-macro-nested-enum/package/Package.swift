// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "nested-enum",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/rule-codes/interface", branch: "main"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "604.0.0"..<"605.0.0"),
    ],
    targets: [
        .macro(
            name: "SmallPlugin",
            dependencies: [
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ]
        ),
        .target(name: "Small", dependencies: ["SmallPlugin"]),
        // Links what the probe needs; probe.sh compiles the generated files against its products.
        .executableTarget(
            name: "Probe",
            dependencies: ["Small", .product(name: "Interface", package: "interface")],
            swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]
        ),
    ]
)
