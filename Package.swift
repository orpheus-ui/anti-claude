// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AntiClaude",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "AntiClaude", targets: ["AntiClaude"])],
    targets: [
        .target(name: "GuardCore"),
        .systemLibrary(name: "CBoundHTTPS", path: "Sources/CBoundHTTPS"),
        .executableTarget(name: "AntiClaude", dependencies: ["GuardCore", "CBoundHTTPS"]),
        .executableTarget(name: "GuardExtension", dependencies: ["GuardCore"]),
        .executableTarget(name: "GuardBridge", dependencies: ["GuardCore"]),
        .testTarget(name: "GuardCoreTests", dependencies: ["GuardCore"])
    ]
)
