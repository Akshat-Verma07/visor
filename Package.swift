// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Visor",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Visor",
            path: "Sources/Visor"
        )
    ]
)
