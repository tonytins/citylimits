// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "CityLimits",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "citylimits", targets: ["CityLimits"]),
    ],
    dependencies: [
        .package(path: "../citylimits-core"),
        .package(path: "../citylimits-network"),
        .package(path: "../citylimits-server"),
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
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "CityLimitsCommands", package: "citylimits-core"),
                .product(name: "CityLimitsText", package: "citylimits-core"),
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "CityLimitsServer", package: "citylimits-server"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Raylib", package: "raylib-swift"),
                .product(name: "Hudini", package: "Hudini"),
                .product(name: "GitVersion", package: "GitVersion"),
            ],
            resources: [
                .copy("Resources/Assets"),
                .copy("Resources/Interface"),
            ],
            plugins: [
                .plugin(name: "GitVersionPlugin", package: "GitVersion"),
            ],
        ),
        // What can be tested of the game with no window, such as its interface documents.
        .testTarget(
            name: "CityLimitsTests",
            dependencies: [
                "CityLimits",
                .product(name: "CityLimitsText", package: "citylimits-core"),
                .product(name: "CityLimitsNetwork", package: "citylimits-network"),
                .product(name: "Hudini", package: "Hudini"),
            ],
        ),
    ],
    swiftLanguageModes: [.v6],
)
