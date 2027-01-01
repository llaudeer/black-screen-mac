// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BlackScreen",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "Core"),
        .executableTarget(name: "BlackScreen", dependencies: ["Core"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
    ]
)
