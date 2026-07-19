import Foundation
import SwiftNAPIGeneratorCore

private enum GeneratorCLIError: Error, CustomStringConvertible {
    case missingOption(String)
    case noInputFiles

    var description: String {
        switch self {
        case .missingOption(let option):
            return "Missing required option \(option)"
        case .noInputFiles:
            return "At least one Swift source file is required"
        }
    }
}

private struct Arguments {
    let outputURL: URL
    let inputURLs: [URL]

    init(_ values: [String]) throws {
        var values = values
        guard
            let outputIndex = values.firstIndex(of: "--output"),
            values.indices.contains(outputIndex + 1)
        else {
            throw GeneratorCLIError.missingOption("--output")
        }

        outputURL = URL(fileURLWithPath: values[outputIndex + 1])
        values.removeSubrange(outputIndex...(outputIndex + 1))
        inputURLs = values.map { URL(fileURLWithPath: $0) }

        guard !inputURLs.isEmpty else {
            throw GeneratorCLIError.noInputFiles
        }
    }
}

do {
    let arguments = try Arguments(Array(CommandLine.arguments.dropFirst()))
    let sources = try arguments.inputURLs.map {
        try String(contentsOf: $0, encoding: .utf8)
    }
    let generated = try NodeModuleGenerator().generateModule(sources: sources)
    try FileManager.default.createDirectory(
        at: arguments.outputURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try generated.write(to: arguments.outputURL, atomically: true, encoding: .utf8)
} catch {
    FileHandle.standardError.write(Data("SwiftNAPIGenerator: \(error)\n".utf8))
    exit(EXIT_FAILURE)
}
