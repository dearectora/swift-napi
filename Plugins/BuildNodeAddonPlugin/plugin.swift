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
        let requestedPackageName = extractor.extractOption(named: "npm-name").first
        let packageVersion = extractor.extractOption(named: "npm-version").first ?? "0.1.0"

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

        let addonFileName = outputName ?? "\(product.name).node"
        let packageName = requestedPackageName ?? npmPackageName(from: product.name)
        let stagingDirectory = context.pluginWorkDirectoryURL.appendingPathComponent("package")
        let stagedIndex = stagingDirectory.appendingPathComponent("index.ts")
        let stagedPackage = stagingDirectory.appendingPathComponent("package.json")
        try generatePackageFiles(
            context: context,
            product: product,
            addonFileName: addonFileName,
            packageName: packageName,
            packageVersion: packageVersion,
            indexOutput: stagedIndex,
            packageOutput: stagedPackage
        )

        var parameters = PackageManager.BuildParameters(
            configuration: configuration,
            logging: .concise,
            echoLogs: true
        )
        #if os(macOS)
        parameters.otherLinkerFlags = ["-undefined", "dynamic_lookup"]
        #endif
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
            addonFileName
        )
        try replaceItem(at: destination, with: artifact.url)
        try replaceItem(
            at: outputDirectory.appendingPathComponent("index.ts"),
            with: stagedIndex
        )
        try replaceItem(
            at: outputDirectory.appendingPathComponent("package.json"),
            with: stagedPackage
        )
        print("Created Node package at \(outputDirectory.path)")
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

    private func generatePackageFiles(
        context: PluginContext,
        product: LibraryProduct,
        addonFileName: String,
        packageName: String,
        packageVersion: String,
        indexOutput: URL,
        packageOutput: URL
    ) throws {
        let sources = product.sourceModules.flatMap { module in
            module.sourceFiles(withSuffix: "swift").map(\.url)
        }
        guard !sources.isEmpty else {
            throw BuildNodeAddonError.noSwiftSources(product.name)
        }

        let generator = try context.tool(named: "SwiftNAPIGenerator")
        let process = Process()
        process.executableURL = generator.url
        process.arguments = [
            "package",
            "--index-output", indexOutput.path,
            "--package-output", packageOutput.path,
            "--addon", addonFileName,
            "--name", packageName,
            "--version", packageVersion
        ] + sources.map(\.path)
        process.standardOutput = FileHandle.standardOutput
        process.standardError = FileHandle.standardError
        try process.run()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw BuildNodeAddonError.packageGenerationFailed(process.terminationStatus)
        }
    }

    private func replaceItem(at destination: URL, with source: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    private func npmPackageName(from productName: String) -> String {
        var result = ""
        for character in productName {
            if character.isUppercase, !result.isEmpty, result.last != "-" {
                result.append("-")
            }
            result.append(contentsOf: character.lowercased())
        }
        return result
    }
}

private enum BuildNodeAddonError: Error, CustomStringConvertible {
    case unrecognizedArguments([String])
    case invalidConfiguration(String)
    case dynamicProductNotFound(String)
    case productMustBeSpecified([String])
    case buildFailed(String)
    case dynamicLibraryNotFound(String)
    case noSwiftSources(String)
    case packageGenerationFailed(Int32)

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
        case .noSwiftSources(let product):
            return "Dynamic product '\(product)' does not contain Swift source files"
        case .packageGenerationFailed(let status):
            return "SwiftNAPIGenerator failed with exit status \(status)"
        }
    }
}
