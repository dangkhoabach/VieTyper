// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VieTyperCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VieTyperCore", targets: ["VieTyperCore"]),
        .executable(name: "vietyper-keys", targets: ["vietyper-keys"]),
    ],
    targets: [
        .target(name: "VieTyperCore"),
        .executableTarget(name: "vietyper-keys", dependencies: ["VieTyperCore"]),
        .testTarget(name: "VieTyperCoreTests", dependencies: ["VieTyperCore"]),
    ]
)
