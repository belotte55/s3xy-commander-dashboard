// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Moteur",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Moteur", targets: ["DashCore", "S3XYCommander"]),
    ],
    targets: [
        .target(name: "S3XYCommander", exclude: ["LICENSE", "MODIFICATIONS.md"]),
        .target(name: "DashCore", dependencies: ["S3XYCommander"]),
        .testTarget(name: "S3XYCommanderTests", dependencies: ["S3XYCommander"]),
        .testTarget(name: "DashCoreTests", dependencies: ["DashCore", "S3XYCommander"]),
    ]
)
