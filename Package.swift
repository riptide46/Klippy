// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Klippy",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Klippy",
            path: "Sources/Klippy",
            swiftSettings: [
                .unsafeFlags(["-strict-concurrency=targeted"])
            ]
        )
    ]
)
