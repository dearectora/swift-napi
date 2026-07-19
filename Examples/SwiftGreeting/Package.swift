// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "SwiftGreeting",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "SwiftGreeting", type: .dynamic, targets: ["SwiftGreeting"])
    ],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .target(
            name: "SwiftGreeting",
            dependencies: [
                .product(name: "SwiftNAPI", package: "napi")
            ],
            linkerSettings: [
                .unsafeFlags(
                    ["-Xlinker", "-undefined", "-Xlinker", "dynamic_lookup"],
                    .when(platforms: [.macOS])
                )
            ],
            plugins: [
                .plugin(name: "SwiftNAPIBuildPlugin", package: "napi")
            ]
        ),
        .testTarget(
            name: "SwiftGreetingTests",
            dependencies: ["SwiftGreeting"]
        )
    ]
)
