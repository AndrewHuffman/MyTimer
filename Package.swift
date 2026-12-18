// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MyTimer",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MyTimerCore"),
        .executableTarget(name: "MyTimer", dependencies: ["MyTimerCore"]),
        .testTarget(name: "MyTimerCoreTests", dependencies: ["MyTimerCore"]),
    ]
)
