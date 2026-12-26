// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MusicPhile",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MusicphileCore",
            targets: ["MusicphileCore"]
        )
    ],
    targets: [
        .target(
            name: "MusicphileCore",
            path: "Sources/MusicphileCore"
        ),
        .testTarget(
            name: "MusicphileCoreTests",
            dependencies: ["MusicphileCore"],
            path: "Tests/MusicphileCoreTests",
            resources: [
                .copy("Fixtures")
            ]
        )
    ]
)
