// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DailyPlateCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "DailyPlateCore", path: "Core"),
        .testTarget(name: "DailyPlateCoreTests", dependencies: ["DailyPlateCore"], path: "Tests")
    ]
)
