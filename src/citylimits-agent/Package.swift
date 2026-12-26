// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "CityLimitsAgent",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "citylimits-agent", targets: ["AgentMain"]),
    ],
    dependencies: [
        .package(path: "../citylimits-core"),
        .package(path: "../citylimits-network"),
        // For the tests alone, which watch a region that's really hosted.
        .package(path: "../citylimits-server"),
        .package(url: "https://github.com/tonytins/GitVersion.git", from: "0.3.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
    ],
    targets: [
        // Watches a region as an agent, and tells what it sees.
        .target(
            name: "CityLimitsAgent",
            dependencies: [
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
        ),
        .executableTarget(
            name: "AgentMain",
            dependencies: [
                "CityLimitsAgent",
                .product(name: "CityLimitsCommands", package: "citylimits-core"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "GitVersion", package: "GitVersion"),
            ],
            plugins: [
                .plugin(name: "GitVersionPlugin", package: "GitVersion"),
            ],
        ),
        .testTarget(
            name: "CityLimitsAgentTests",
            dependencies: [
                "CityLimitsAgent",
                .product(name: "CityLimitsServer", package: "citylimits-server"),
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
            ],
        ),
    ],
    swiftLanguageModes: [.v6],
)
