// swift-tools-version: 6.0
// CapitalCore — финансовое ядро CAPITAL OS на Swift (порт src/core/*.ts).
// Только Foundation: собирается и тестируется на macOS, iOS и Linux.
import PackageDescription

let package = Package(
    name: "CapitalCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "CapitalCore", targets: ["CapitalCore"])],
    targets: [
        .target(name: "CapitalCore"),
        .testTarget(
            name: "CapitalCoreTests",
            dependencies: ["CapitalCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
