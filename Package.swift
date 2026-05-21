// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "TouchBarCodex",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TouchBarCodex", targets: ["TouchBarCodexRunner"])
    ],
    targets: [
        .target(
            name: "TouchBarCodex"
        ),
        .executableTarget(
            name: "TouchBarCodexRunner",
            dependencies: ["TouchBarCodex"]
        ),
        .testTarget(
            name: "TouchBarCodexTests",
            dependencies: ["TouchBarCodex"]
        )
    ]
)
