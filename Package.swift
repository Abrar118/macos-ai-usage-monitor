// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AIUsageMonitor",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "AIUsageCore", targets: ["AIUsageCore"]),
        .executable(name: "AIUsageMonitor", targets: ["AIUsageMonitor"]),
    ],
    targets: [
        .target(
            name: "AIUsageCore",
            path: "Sources/AIUsageCore"
        ),
        .executableTarget(
            name: "AIUsageMonitor",
            dependencies: ["AIUsageCore"],
            path: "Sources/AIUsageMonitor"
        ),
        .testTarget(
            name: "AIUsageCoreTests",
            dependencies: ["AIUsageCore"],
            path: "Tests/AIUsageCoreTests"
        ),
    ]
)
