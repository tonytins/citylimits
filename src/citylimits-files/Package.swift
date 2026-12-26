// swift-tools-version: 6.3

import PackageDescription

// The files CityLimits keeps cities and challenges in, and nothing of the simulation, so the core
// and every other package can build on it.
let package = Package(
    name: "CityLimitsFiles",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "CityLimitsFiles", targets: ["CityLimitsFiles"]),
    ],
    targets: [
        .target(name: "CityLimitsFiles"),
        .testTarget(name: "CityLimitsFilesTests", dependencies: ["CityLimitsFiles"], exclude: ["Fixtures"]),
    ],
    swiftLanguageModes: [.v6],
)
