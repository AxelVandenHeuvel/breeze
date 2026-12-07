// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BreezeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "BreezeKit", targets: ["BreezeKit"])
    ],
    targets: [
        .target(
            name: "BreezeKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "BreezeKitTests",
            dependencies: ["BreezeKit"]
        ),
    ]
)
