import Foundation
import PackagePlugin

@main
struct SwiftNAPIBuildPlugin: BuildToolPlugin {
    func createBuildCommands(
        context: PluginContext,
        target: any Target
    ) async throws -> [Command] {
        guard let sourceTarget = target as? any SourceModuleTarget else {
            return []
        }

        let sources = sourceTarget.sourceFiles(withSuffix: "swift").map(\.url)
        guard !sources.isEmpty else {
            return []
        }

        let generator = try context.tool(named: "SwiftNAPIGenerator")
        let output = context.pluginWorkDirectoryURL
            .appendingPathComponent("NodeModule.generated.swift")

        return [
            .buildCommand(
                displayName: "Generating Node-API registry for \(target.name)",
                executable: generator.url,
                arguments: ["registry", "--output", output.path] + sources.map(\.path),
                inputFiles: sources,
                outputFiles: [output]
            )
        ]
    }
}
