// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ImagePir",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ImagePir",
            path: "Sources/ImagePir"
        ),
        .testTarget(
            name: "ImagePirTests",
            dependencies: ["ImagePir"],
            path: "Tests/ImagePirTests"
        ),
    ]
)
