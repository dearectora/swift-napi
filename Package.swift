// swift-tools-version: 6.0

import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "SwiftNAPI",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "SwiftNAPI", targets: ["SwiftNAPI"]),
        .plugin(name: "SwiftNAPIBuildPlugin", targets: ["SwiftNAPIBuildPlugin"]),
        .plugin(name: "BuildNodeAddonPlugin", targets: ["BuildNodeAddonPlugin"])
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
            name: "SwiftNAPI",
            dependencies: ["CNodeAPI", "NodeAPIMacrosPlugin"]
        ),
        .target(
            name: "SwiftNAPIGeneratorCore",
            dependencies: [
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ]
        ),
        .executableTarget(
            name: "SwiftNAPIGenerator",
            dependencies: ["SwiftNAPIGeneratorCore"]
        ),
        .plugin(
            name: "SwiftNAPIBuildPlugin",
            capability: .buildTool(),
            dependencies: ["SwiftNAPIGenerator"]
        ),
        .plugin(
            name: "BuildNodeAddonPlugin",
            capability: .command(
                intent: .custom(
                    verb: "build-node-addon",
                    description: "Build a Swift dynamic library and package it as a Node-API addon"
                ),
                permissions: [
                    .writeToPackageDirectory(
                        reason: "Write the packaged .node addon to the dist directory"
                    )
                ]
            ),
            dependencies: ["SwiftNAPIGenerator"]
        ),
        .testTarget(
            name: "NodeAPIMacrosPluginTests",
            dependencies: [
                "NodeAPIMacrosPlugin",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax")
            ]
        ),
        .testTarget(
            name: "SwiftNAPIGeneratorCoreTests",
            dependencies: ["SwiftNAPIGeneratorCore"]
        )
    ]
)
