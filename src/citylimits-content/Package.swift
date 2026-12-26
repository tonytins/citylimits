// swift-tools-version: 6.3

import PackageDescription

// What's in the game that isn't code, and where to find it: the base game's folders, the scenarios, the
// cities, and the text. It knows nothing of what they mean, so it depends on nothing.
let package = Package(
    name: "CityLimitsContent",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "CityLimitsContent", targets: ["CityLimitsContent"]),
    ],
    targets: [
        .target(
            name: "CityLimitsContent",
            resources: [.copy("Resources/Common"), .copy("Resources/Scenarios"), .copy("Resources/Cities"), .copy("Resources/Text")],
        ),
        .testTarget(name: "CityLimitsContentTests", dependencies: ["CityLimitsContent"]),
    ],
    swiftLanguageModes: [.v6],
)
