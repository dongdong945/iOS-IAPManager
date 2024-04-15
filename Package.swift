// swift-tools-version: 5.10
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "optional-ios-swift",
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "optional-ios-swift",
            targets: ["optional-ios-swift"]),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "optional-ios-swift"),
        .testTarget(
            name: "optional-ios-swiftTests",
            dependencies: ["optional-ios-swift"]),
    ]
)
