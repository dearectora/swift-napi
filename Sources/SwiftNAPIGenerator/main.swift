import Foundation
import SwiftNAPIGeneratorCore

private enum GeneratorCLIError: Error, CustomStringConvertible {
    case missingCommand
    case unknownCommand(String)
    case missingOption(String)
    case noInputFiles

    var description: String {
        switch self {
        case .missingCommand:
            return "Expected the 'registry' or 'package' command"
        case .unknownCommand(let command):
            return "Unknown command '\(command)'"
        case .missingOption(let option):
            return "Missing required option \(option)"
        case .noInputFiles:
            return "At least one Swift source file is required"
        }
    }
}

private struct ParsedArguments {
    private(set) var values: [String]

    mutating func requiredOption(_ name: String) throws -> String {
        guard
            let index = values.firstIndex(of: name),
            values.indices.contains(index + 1)
        else {
            throw GeneratorCLIError.missingOption(name)
        }
        let value = values[index + 1]
        values.removeSubrange(index...(index + 1))
        return value
    }

    mutating func inputURLs() throws -> [URL] {
        let urls = values.map { URL(fileURLWithPath: $0) }
        guard !urls.isEmpty else {
            throw GeneratorCLIError.noInputFiles
        }
        values.removeAll()
        return urls
    }
}

private func readSources(from urls: [URL]) throws -> [String] {
    try urls.map { try String(contentsOf: $0, encoding: .utf8) }
}

private func write(_ contents: String, to url: URL) throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try contents.write(to: url, atomically: true, encoding: .utf8)
}

do {
    var commandLine = Array(CommandLine.arguments.dropFirst())
    guard let command = commandLine.first else {
        throw GeneratorCLIError.missingCommand
    }
    commandLine.removeFirst()
    var arguments = ParsedArguments(values: commandLine)
    let generator = NodeModuleGenerator()

    switch command {
    case "registry":
        let output = URL(fileURLWithPath: try arguments.requiredOption("--output"))
        let sources = try readSources(from: arguments.inputURLs())
        try write(try generator.generateModule(sources: sources), to: output)

    case "package":
        let indexOutput = URL(fileURLWithPath: try arguments.requiredOption("--index-output"))
        let packageOutput = URL(fileURLWithPath: try arguments.requiredOption("--package-output"))
        let addonFileName = try arguments.requiredOption("--addon")
        let packageName = try arguments.requiredOption("--name")
        let version = try arguments.requiredOption("--version")
        let sources = try readSources(from: arguments.inputURLs())
        try write(
            try generator.generateTypeScriptModule(
                sources: sources,
                addonFileName: addonFileName
            ),
            to: indexOutput
        )
        try write(
            try generator.generatePackageJSON(
                packageName: packageName,
                version: version,
                addonFileName: addonFileName
            ),
            to: packageOutput
        )

    default:
        throw GeneratorCLIError.unknownCommand(command)
    }
} catch {
    FileHandle.standardError.write(Data("SwiftNAPIGenerator: \(error)\n".utf8))
    exit(EXIT_FAILURE)
}
