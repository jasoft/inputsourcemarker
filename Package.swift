// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "InputSourceMarker",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "InputSourceMarker",
            dependencies: [],
            path: "Sources/InputSourceMarker"
        )
    ]
)
