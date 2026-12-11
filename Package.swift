// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchUse",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NotchUse",
            path: "Sources/NotchUse"
        )
    ]
)
