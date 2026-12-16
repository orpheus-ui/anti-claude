// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AntiClaude",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AntiClaude", targets: ["AntiClaude"]),
        .executable(name: "AntiClaudeFirewall", targets: ["FirewallHelper"]),
        .executable(name: "VPNDiagnostic", targets: ["VPNDiagnostic"])
    ],
    targets: [
        .target(name: "GuardCore"),
        .systemLibrary(name: "CBoundHTTPS", path: "Sources/CBoundHTTPS"),
        .executableTarget(name: "AntiClaude", dependencies: ["GuardCore", "CBoundHTTPS"]),
        .executableTarget(name: "FirewallHelper", dependencies: ["GuardCore"]),
        .executableTarget(name: "GuardExtension", dependencies: ["GuardCore"]),
        .executableTarget(name: "GuardBridge", dependencies: ["GuardCore"]),
        .executableTarget(name: "VPNDiagnostic", dependencies: ["GuardCore"]),
        .testTarget(name: "GuardCoreTests", dependencies: ["GuardCore"])
    ]
)
