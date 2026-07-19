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

    #expect(NodeModuleGenerator().exports(in: source) == [
        NodeExport(name: "greeting"),
        NodeExport(name: "sum")
    ])
}

@Test func rendersSingleModuleRegistration() throws {
    let generated = NodeModuleGenerator().render(exports: [
        NodeExport(name: "greeting"),
        NodeExport(name: "sum")
    ])

    #expect(generated.components(separatedBy: "napi_register_module_v1").count == 2)
    #expect(generated.contains("__node_greeting"))
    #expect(generated.contains("__node_sum"))
    #expect(generated.contains("napi_set_named_property"))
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
