// swift-tools-version: 6.3

import PackageDescription

// Mods' scripts, in Lua, beside a city. It's apart from the core so the simulation has no Lua in it.
let package = Package(
    name: "CityLimitsScripts",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "CityLimitsScripts", targets: ["CityLimitsScripts"]),
    ],
    dependencies: [
        .package(path: "../citylimits-core"),
        .package(url: "https://github.com/tonytins/Nightwing.git", branch: "main"),
    ],
    targets: [
        .target(
            name: "CityLimitsScripts",
            dependencies: [
                .product(name: "CityLimitsCore", package: "citylimits-core"),
                .product(name: "Nightwing", package: "Nightwing"),
            ],
        ),
        .testTarget(
            name: "CityLimitsScriptsTests",
            dependencies: ["CityLimitsScripts", .product(name: "CityLimitsCore", package: "citylimits-core")],
        ),
    ],
    swiftLanguageModes: [.v6],
)
