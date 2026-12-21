// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PixlpalMac",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "PixlpalMac", path: "Sources/PixlpalMac")
    ]
)
