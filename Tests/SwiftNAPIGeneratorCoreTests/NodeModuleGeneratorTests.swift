import Foundation
import Testing
@testable import SwiftNAPIGeneratorCore

@Test func discoversTopLevelNodeFunctions() throws {
    let source = """
        import SwiftNAPI

        @NodeFunction
        public func greeting(str: String) -> String { str }

        public func internalOnly() {}

        @SwiftNAPI.NodeFunction
        public func sum(lhs: Int, rhs: Int) -> Int { lhs + rhs }
        """

    let exports = NodeModuleGenerator().exports(in: source)
    #expect(exports.map(\.name) == ["greeting", "sum"])
    #expect(exports[0].parameters == [
        NodeExportParameter(name: "str", type: "String")
    ])
    #expect(exports[1].returnType == "Int")
}

@Test func rendersSingleModuleRegistration() throws {
    let generated = NodeModuleGenerator().renderRegistry(exports: [
        NodeExport(name: "greeting"),
        NodeExport(name: "sum")
    ])

    #expect(generated.components(separatedBy: "napi_register_module_v1").count == 2)
    #expect(generated.contains("__node_greeting"))
    #expect(generated.contains("__node_sum"))
    #expect(generated.contains("napi_set_named_property"))
}

@Test func generatesTypedTypeScriptModule() throws {
    let source = """
        @NodeFunction
        func greeting(str: String, excited: Bool) -> String { str }

        @NodeFunction
        func notify(_ value: Int) { }
        """

    let generated = try NodeModuleGenerator().generateTypeScriptModule(
        sources: [source],
        addonFileName: "Example.node"
    )

    #expect(generated.contains("greeting(str: string, excited: boolean): string"))
    #expect(generated.contains("notify(value: number): void"))
    #expect(generated.contains("require(\"./Example.node\")"))
    #expect(generated.contains("export function greeting"))
}

@Test func generatesNpmPackageManifest() throws {
    let generated = try NodeModuleGenerator().generatePackageJSON(
        packageName: "swift-greeting",
        version: "1.2.3",
        addonFileName: "SwiftGreeting.node"
    )
    let object = try #require(
        JSONSerialization.jsonObject(with: Data(generated.utf8)) as? [String: Any]
    )

    #expect(object["name"] as? String == "swift-greeting")
    #expect(object["version"] as? String == "1.2.3")
    #expect(object["main"] as? String == "./index.ts")
    #expect(object["files"] as? [String] == ["index.ts", "SwiftGreeting.node"])
}

@Test func rejectsDuplicateExportNames() {
    let first = "@NodeFunction func value(input: Int) -> Int { input }"
    let second = "@NodeFunction func value(input: String) -> String { input }"

    #expect(throws: NodeModuleGeneratorError.duplicateExport("value")) {
        try NodeModuleGenerator().generateModule(sources: [first, second])
    }
}

@Test func ignoresNestedNodeFunctions() {
    let source = """
        enum Nested {
            @NodeFunction
            static func value() -> Int { 1 }
        }
        """

    #expect(NodeModuleGenerator().exports(in: source).isEmpty)
}
