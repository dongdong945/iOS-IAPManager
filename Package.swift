// swift-tools-version: 5.10
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "IAPManager",
    platforms: [.macOS(.v10_15), .iOS(.v14), .tvOS(.v14), .watchOS(.v6), .macCatalyst(.v14)],
    products: [
        .library(name: "IAPManagerCore", targets: ["IAPManagerCore"]),
        .library(name: "IAPManagerRC", targets: ["IAPManagerRC"]),
        .library(name: "IAPManagerAdpt", targets: ["IAPManagerAdpt"]),
        .library(name: "IAPManagerSuperwall", targets: ["IAPManagerSuperwall"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/retro-labs/iOS-FIREvents.git",
            .upToNextMajor(from: "6.3.0")
        ),
        .package(
            url: "https://github.com/RevenueCat/purchases-ios.git",
            .upToNextMajor(from: "4.40.0")
        ),
        .package(
            url: "https://github.com/adaptyteam/AdaptySDK-iOS.git",
            .upToNextMajor(from: "3.8.0")
        ),
        .package(
            url: "https://github.com/superwall/Superwall-iOS.git",
            .upToNextMajor(from: "3.6.6")
        ),
        .package(
            url: "https://github.com/Alamofire/Alamofire.git",
            .upToNextMajor(from: "5.0.0")
        )
    ],
    targets: [
        .target(
            name: "IAPManagerCore",
            dependencies: [
                .product(name: "FIREvents", package: "iOS-FIREvents"),
                "Alamofire"
            ],
            path: "Sources/Core"
        ),
        .target(
            name: "IAPManagerRC",
            dependencies: [
                "IAPManagerCore",
                .product(name: "RevenueCat", package: "purchases-ios")
            ],
            path: "Sources/RC"
        ),
        .target(
            name: "IAPManagerAdpt",
            dependencies: [
                "IAPManagerCore",
                .product(name: "Adapty", package: "AdaptySDK-iOS")
            ],
            path: "Sources/Adpt"
        ),
        .target(
            name: "IAPManagerSuperwall",
            dependencies: [
                .product(name: "SuperwallKit", package: "Superwall-iOS")
            ],
            path: "Sources/Superwall"
        )
    ]
)
