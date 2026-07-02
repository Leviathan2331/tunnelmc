// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TunnelMC",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "TunnelMC",
            path: "Sources/TunnelMC"
        )
    ]
)
