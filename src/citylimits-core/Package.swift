// swift-tools-version: 6.3

import PackageDescription

// Everything about CityLimits that needs no window: the game, and later the server and the agent
// client, are packages of their own beside this one, which depend on it by path.
let package = Package(
    name: "CityLimitsCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "CityLimitsCore", targets: ["CityLimitsCore"]),
        .library(name: "CityLimitsText", targets: ["CityLimitsText"]),
        .library(name: "CityLimitsCommands", targets: ["CityLimitsCommands"]),
    ],
    dependencies: [
        .package(path: "../citylimits-files"),
        .package(path: "../citylimits-content"),
        .package(url: "https://github.com/tonytins/swift-cst.git", from: "0.4.1"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.17.0"),
        .package(url: "https://github.com/apple/swift-configuration.git", from: "1.5.0"),
    ],
    targets: [
        // The world and the simulation: plain Swift with no engine, so tests run without a window.
        // It logs through swift-log's API; the program it runs in decides where the log goes.
        .target(
            name: "CityLimitsCore",
            dependencies: [
                .product(name: "CityLimitsFiles", package: "citylimits-files"),
                .product(name: "CityLimitsContent", package: "citylimits-content"),
                .product(name: "Logging", package: "swift-log"),
                // A mod's words.
                .product(name: "SwiftCST", package: "swift-cst"),
            ],
        ),
        // The game's text, looked up in the content's tables.
        .target(
            name: "CityLimitsText",
            dependencies: [
                "CityLimitsCore",
                .product(name: "CityLimitsContent", package: "citylimits-content"),
                .product(name: "SwiftCST", package: "swift-cst"),
            ],
        ),
        // The command line, which tests run as a script does: everything that needs no window.
        .target(
            name: "CityLimitsCommands",
            dependencies: [
                "CityLimitsCore",
                "CityLimitsText",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Configuration", package: "swift-configuration"),
            ],
        ),
        .testTarget(
            name: "CityLimitsCoreTests",
            dependencies: [
                "CityLimitsCore", "CityLimitsCommands", "CityLimitsText",
                .product(name: "CityLimitsFiles", package: "citylimits-files"),
                .product(name: "CityLimitsContent", package: "citylimits-content"),
            ],
            exclude: ["Fixtures"],
        ),
        .testTarget(
            name: "CityLimitsTextTests",
            dependencies: [
                "CityLimitsText",
                .product(name: "CityLimitsContent", package: "citylimits-content"),
                .product(name: "SwiftCST", package: "swift-cst"),
            ],
        ),
    ],
    swiftLanguageModes: [.v6],
)
