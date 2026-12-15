// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DefaultApp",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(
            name: "DefaultApp",
            path: "Sources/DefaultApp"
        ),
        .testTarget(
            name: "DefaultAppTests",
            dependencies: ["DefaultApp"],
            path: "Tests/DefaultAppTests"
        ),
    ]
)
