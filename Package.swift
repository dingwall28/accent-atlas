// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AccentArcadeCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AccentArcadeCore", targets: ["AccentArcadeCore"])
    ],
    targets: [
        .target(
            name: "AccentArcadeCore",
            path: "AccentArcade/Core",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "AccentArcadeCoreTests",
            dependencies: ["AccentArcadeCore"],
            path: "Tests/AccentArcadeCoreTests"
        )
    ]
)
