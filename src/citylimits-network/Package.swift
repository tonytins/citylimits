// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "CityLimitsNetwork",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "CityLimitsNetwork", targets: ["CityLimitsNetwork"]),
    ],
    dependencies: [
        .package(path: "../citylimits-core"),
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
        .testTarget(
            name: "CityLimitsNetworkTests",
            dependencies: ["CityLimitsNetwork", .product(name: "CityLimitsCore", package: "citylimits-core"), .product(name: "Crypto", package: "swift-crypto")],
            resources: [.copy("Conversations")],
        ),
    ],
    swiftLanguageModes: [.v6],
)
