// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "CityLimits",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "citylimits", targets: ["CityLimits"]),
    ],
    dependencies: [
        .package(path: "../citylimits-content"),
        .package(path: "../citylimits-core"),
        .package(path: "../citylimits-network"),
        .package(path: "../citylimits-server"),
        .package(path: "../citylimits-scripts"),
        .package(url: "https://github.com/tonytins/raylib-swift", branch: "main"),
        .package(url: "https://github.com/tonytins/Hudini.git", branch: "main"),
        .package(url: "https://github.com/tonytins/GitVersion.git", from: "0.3.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.17.0"),
    ],
    targets: [
        // The game: the window, the sessions (play and the editor), and the drawing.
        .executableTarget(
            name: "CityLimits",
            dependencies: [
                .product(name: "CityLimitsContent", package: "citylimits-content"),
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "CityLimitsCommands", package: "citylimits-core"),
                .product(name: "CityLimitsText", package: "citylimits-core"),
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "CityLimitsServer", package: "citylimits-server"),
                .product(name: "CityLimitsScripts", package: "citylimits-scripts"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Raylib", package: "raylib-swift"),
                .product(name: "Hudini", package: "Hudini"),
                .product(name: "GitVersion", package: "GitVersion"),
            ],
            resources: [
                .copy("Resources/Assets"),
                .copy("Resources/Interface"),
                .copy("Resources/Licences"),
            ],
            plugins: [
                .plugin(name: "GitVersionPlugin", package: "GitVersion"),
                .plugin(name: "CreditsPlugin"),
            ],
        ),
        // Who worked on the game, read from Git as it's built, for About CityLimits.
        .executableTarget(name: "CreditsGenerator"),
        .plugin(name: "CreditsPlugin", capability: .buildTool(), dependencies: ["CreditsGenerator"]),
        // What can be tested of the game with no window, such as its interface documents.
        .testTarget(
            name: "CityLimitsTests",
            dependencies: [
                "CityLimits",
                "CreditsGenerator",
                .product(name: "CityLimitsText", package: "citylimits-core"),
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "Hudini", package: "Hudini"),
            ],
        ),
    ],
    swiftLanguageModes: [.v6],
)
