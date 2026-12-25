// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "CursorLockKit",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "CursorLockKit", targets: ["CursorLockKit"])
    ],
    targets: [
        .target(name: "CursorLockKit"),
        .testTarget(name: "CursorLockKitTests", dependencies: ["CursorLockKit"])
    ]
)
