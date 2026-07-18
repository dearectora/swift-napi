// swift-tools-version: 6.0

import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "NodeAPIMacros",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "NodeAPIMacro", targets: ["NodeAPIMacro"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "603.0.0")
    ],
    targets: [
        .target(
            name: "CNodeAPI",
            publicHeadersPath: "include"
        ),
        .macro(
            name: "NodeAPIMacrosPlugin",
            dependencies: [
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax")
            ]
        ),
        .target(
            name: "NodeAPIMacro",
            dependencies: ["CNodeAPI", "NodeAPIMacrosPlugin"]
        ),
        .testTarget(
            name: "NodeAPIMacrosPluginTests",
            dependencies: [
                "NodeAPIMacrosPlugin",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax")
            ]
        )
    ]
)
