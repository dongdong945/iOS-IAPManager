// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "IAPManager",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "IAPManagerCore", targets: ["IAPManagerCore"]),
        .library(name: "IAPManagerRC", targets: ["IAPManagerRC"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/dongdong945/iOS-FIREvents.git",
            .upToNextMajor(from: "8.0.0")
        ),
        .package(
            url: "https://github.com/RevenueCat/purchases-ios.git",
            .upToNextMajor(from: "5.80.0")
        )
    ],
    targets: [
        .target(
            name: "IAPManagerCore",
            dependencies: [
                .product(name: "FIREvents", package: "iOS-FIREvents")
            ],
            path: "Sources/Core",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .target(
            name: "IAPManagerRC",
            dependencies: [
                "IAPManagerCore",
                .product(name: "RevenueCat", package: "purchases-ios")
            ],
            path: "Sources/RC",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
