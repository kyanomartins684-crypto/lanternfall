// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LanternCore",
    platforms: [.iOS("18.0"), .macOS("14.0")],
    products: [
        .library(name: "LanternCore", targets: ["LanternCore"])
    ],
    targets: [
        .target(
            name: "LanternCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "LanternCoreTests",
            dependencies: ["LanternCore"]
        )
    ]
)
