// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QHold",
    platforms: [.macOS(.v14)],
    targets: [
        // Hold-timing rules only: no AppKit, no event tap, no clock.
        .target(name: "QHoldCore"),
        .executableTarget(name: "QHold", dependencies: ["QHoldCore"]),
        .testTarget(name: "QHoldCoreTests", dependencies: ["QHoldCore"]),
        .testTarget(name: "QHoldTests", dependencies: ["QHold", "QHoldCore"]),
    ]
)
