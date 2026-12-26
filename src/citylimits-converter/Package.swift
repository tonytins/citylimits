// swift-tools-version: 6.3

import PackageDescription

// The program that turns one kind of city or challenge file into another, on the files' library
// alone: no game and no simulation.
let package = Package(
    name: "CityLimitsConverter",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "citylimits-converter", targets: ["CityLimitsConverter"]),
    ],
    dependencies: [
        .package(path: "../citylimits-files"),
        .package(url: "https://github.com/tonytins/GitVersion.git", from: "0.3.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
    ],
    targets: [
        .executableTarget(
            name: "CityLimitsConverter",
            dependencies: [
                .product(name: "CityLimitsFiles", package: "citylimits-files"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "GitVersion", package: "GitVersion"),
            ],
            plugins: [
                .plugin(name: "GitVersionPlugin", package: "GitVersion"),
            ],
        ),
        .testTarget(
            name: "CityLimitsConverterTests",
            dependencies: [
                "CityLimitsConverter",
                .product(name: "CityLimitsFiles", package: "citylimits-files"),
            ],
            exclude: ["Fixtures"],
        ),
    ],
    swiftLanguageModes: [.v6],
)
