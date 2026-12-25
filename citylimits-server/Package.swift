// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "CityLimitsServer",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "citylimits-server", targets: ["Main"]),
        .library(name: "CityLimitsServer", targets: ["CityLimitsServer"]),
    ],
    dependencies: [
        .package(path: "../citylimits-core"),
        .package(path: "../citylimits-network"),
        .package(path: "../citylimits-scripts"),
        .package(url: "https://github.com/tonytins/GitVersion.git", from: "0.3.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
    ],
    targets: [
        // A region of cities, the folder it's kept in, and the lines that drive it. The game hosts
        // a region with it too.
        .target(
            name: "CityLimitsServer",
            dependencies: [
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "CityLimitsScripts", package: "citylimits-scripts"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
        ),
        .executableTarget(
            name: "Main",
            dependencies: [
                "CityLimitsServer",
                .product(name: "CityLimitsCommands", package: "citylimits-core"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "GitVersion", package: "GitVersion"),
            ],
            plugins: [
                .plugin(name: "GitVersionPlugin", package: "GitVersion"),
            ],
        ),
        .testTarget(
            name: "CityLimitsServerTests",
            dependencies: [
                "CityLimitsServer",
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
            ],
        ),
    ],
    swiftLanguageModes: [.v6],
)
