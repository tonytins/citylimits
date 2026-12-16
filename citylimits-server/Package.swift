// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "CityLimitsServer",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "citylimits-server", targets: ["Main"]),
        .library(name: "CityLimitsServer", targets: ["CityLimitsServer"]),
        .library(name: "CityLimitsNetwork", targets: ["CityLimitsNetwork"]),
    ],
    dependencies: [
        .package(path: "../citylimits-core"),
        .package(url: "https://github.com/tonytins/GitVersion.git", from: "0.3.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.3.0"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.106.0"),
    ],
    targets: [
        // What both ends of a connection share: keys, invites, the handshake, and sealed lines.
        .target(
            name: "CityLimitsNetwork",
            dependencies: [
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
            ],
        ),
        // A region of cities, the folder it's kept in, and the lines that drive it. The game will
        // host a region with it too.
        .target(
            name: "CityLimitsServer",
            dependencies: [
                "CityLimitsNetwork",
                .product(name: "CityLimitsCore", package: "citylimits-core"),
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
            name: "CityLimitsNetworkTests",
            dependencies: ["CityLimitsNetwork", .product(name: "CityLimitsCore", package: "citylimits-core"), .product(name: "Crypto", package: "swift-crypto")],
            resources: [.copy("Conversations")],
        ),
        .testTarget(
            name: "CityLimitsServerTests",
            dependencies: ["CityLimitsServer", "CityLimitsNetwork", .product(name: "CityLimitsCore", package: "citylimits-core")],
        ),
    ],
    swiftLanguageModes: [.v6],
)
