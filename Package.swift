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
        .package(path: "NodeAPIMacros")
    ],
    targets: [
        .target(
            name: "SwiftGreeting",
            dependencies: [
                .product(name: "NodeAPIMacro", package: "NodeAPIMacros")
            ],
            linkerSettings: [
                .unsafeFlags(
                    ["-Xlinker", "-undefined", "-Xlinker", "dynamic_lookup"],
                    .when(platforms: [.macOS])
                )
            ]
        ),
        .testTarget(
            name: "SwiftGreetingTests",
            dependencies: ["SwiftGreeting"]
        )
    ]
)
