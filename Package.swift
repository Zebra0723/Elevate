// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Elevate",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Elevate",
            path: "Sources/Elevate"
        )
    ]
)
