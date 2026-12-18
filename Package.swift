// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "STBaseProject",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "STBaseProject",
            targets: ["STBaseProject"]
        )
    ],
    targets: [
        .target(
            name: "STBaseProject",
            path: "Sources",
            resources: [
                .copy("PrivacyInfo.xcprivacy")
            ]
        ),
        .testTarget(
            name: "STCoreTests",
            dependencies: ["STBaseProject"],
            path: "Tests/STCoreTests"
        ),
        .testTarget(
            name: "STBaseProjectTests",
            dependencies: ["STBaseProject"],
            path: "Tests/STBaseProjectTests"
        )
    ],
    swiftLanguageVersions: [.v5]
)
