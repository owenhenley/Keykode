// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Keykode",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "Keykode",
            targets: ["Keykode"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/nalexn/ViewInspector.git",
            .upToNextMinor(from: "0.10.5")
        ),
        .package(
            url: "https://github.com/pointfreeco/swift-snapshot-testing.git",
            .upToNextMinor(from: "1.19.7")
        ),
    ],
    targets: [
        .target(
            name: "CXXHash",
            path: "Sources/CXXHash",
            cSettings: [
                .define("XXH_STATIC_LINKING_ONLY"),
                .unsafeFlags(["-O3"], .when(configuration: .release)),
            ]
        ),
        .executableTarget(
            name: "Keykode",
            dependencies: [
                .target(name: "CXXHash"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
                // Apple Silicon optimizations
                .unsafeFlags(["-Osize"], .when(configuration: .release)),
            ],
        ),
        .target(
            name: "KeykodeTestResources",
            path: "Tests/KeykodeTests/Fixtures",
            resources: [
                .copy("ascmhl"),
            ],
        ),
        .testTarget(
            name: "KeykodeTests",
            dependencies: [
                "Keykode",
                "KeykodeTestResources",
                .target(name: "CXXHash"),
                .product(name: "ViewInspector", package: "ViewInspector"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ],
            exclude: ["UI/__Snapshots__", "Fixtures"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
    ]
)
