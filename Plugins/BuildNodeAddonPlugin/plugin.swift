import Foundation
import PackagePlugin

@main
struct BuildNodeAddonPlugin: CommandPlugin {
    func performCommand(
        context: PluginContext,
        arguments: [String]
    ) async throws {
        var extractor = ArgumentExtractor(arguments)
        let requestedProduct = extractor.extractOption(named: "product").first
        let configurationName = extractor.extractOption(named: "configuration").first ?? "release"
        let outputName = extractor.extractOption(named: "output").first

        guard extractor.unextractedOptionsOrFlags.isEmpty,
              extractor.remainingArguments.isEmpty else {
            throw BuildNodeAddonError.unrecognizedArguments(arguments)
        }

        let product = try selectDynamicLibraryProduct(
            named: requestedProduct,
            in: context.package
        )
        guard let configuration = PackageManager.BuildConfiguration(rawValue: configurationName) else {
            throw BuildNodeAddonError.invalidConfiguration(configurationName)
        }

        let parameters = PackageManager.BuildParameters(
            configuration: configuration,
            logging: .concise,
            echoLogs: true
        )
        let result = try packageManager.build(
            .product(product.name),
            parameters: parameters
        )
        guard result.succeeded else {
            throw BuildNodeAddonError.buildFailed(result.logText)
        }

        guard let artifact = matchingArtifact(for: product.name, in: result.builtArtifacts) else {
            throw BuildNodeAddonError.dynamicLibraryNotFound(product.name)
        }

        let outputDirectory = context.package.directoryURL.appendingPathComponent("dist")
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        let destination = outputDirectory.appendingPathComponent(
            outputName ?? "\(product.name).node"
        )
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: artifact.url, to: destination)
        print("Created \(destination.path)")
    }

    private func selectDynamicLibraryProduct(
        named requestedName: String?,
        in package: Package
    ) throws -> LibraryProduct {
        let products = package.products(ofType: LibraryProduct.self).filter { $0.kind == .dynamic }
        if let requestedName {
            guard let product = products.first(where: { $0.name == requestedName }) else {
                throw BuildNodeAddonError.dynamicProductNotFound(requestedName)
            }
            return product
        }
        guard products.count == 1, let product = products.first else {
            throw BuildNodeAddonError.productMustBeSpecified(products.map(\.name))
        }
        return product
    }

    private func matchingArtifact(
        for productName: String,
        in artifacts: [PackageManager.BuildResult.BuiltArtifact]
    ) -> PackageManager.BuildResult.BuiltArtifact? {
        let dynamicLibraries = artifacts.filter { $0.kind == .dynamicLibrary }
        return dynamicLibraries.first { artifact in
            let baseName = artifact.url.deletingPathExtension().lastPathComponent
            return baseName == productName || baseName == "lib\(productName)"
        } ?? dynamicLibraries.first
    }
}

private enum BuildNodeAddonError: Error, CustomStringConvertible {
    case unrecognizedArguments([String])
    case invalidConfiguration(String)
    case dynamicProductNotFound(String)
    case productMustBeSpecified([String])
    case buildFailed(String)
    case dynamicLibraryNotFound(String)

    var description: String {
        switch self {
        case .unrecognizedArguments(let arguments):
            return "Unrecognized arguments: \(arguments.joined(separator: " "))"
        case .invalidConfiguration(let configuration):
            return "Invalid configuration '\(configuration)'; expected debug or release"
        case .dynamicProductNotFound(let name):
            return "No dynamic library product named '\(name)' was found"
        case .productMustBeSpecified(let products):
            return "Pass --product <name>; available dynamic products: \(products.joined(separator: ", "))"
        case .buildFailed(let log):
            return "Swift build failed\n\(log)"
        case .dynamicLibraryNotFound(let product):
            return "SwiftPM did not return a dynamic library artifact for '\(product)'"
        }
    }
}
