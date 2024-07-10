// swift-tools-version: 5.10
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "IAPManager",
    platforms: [.macOS(.v10_15), .iOS(.v14), .tvOS(.v14), .watchOS(.v6), .macCatalyst(.v14)],
    products: [
        .library(
            name: "IAPManager",
            targets: ["IAPManager"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/retro-labs/optional-ios-swift.git",
            branch: "FIREvents"
        )
    ],
    targets: [
        .target(
            name: "IAPManager",
            dependencies: [
                .product(
                    name: "FIREvents",
                    package: "optional-ios-swift"
                )
            ],
            path: "Sources/Core"
        )
    ]
)
