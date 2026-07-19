import SwiftSyntax
import SwiftSyntaxBuilder
import Testing
@testable import NodeAPIMacrosPlugin

@Test func parserBuildsSignatureModel() throws {
    let function = try FunctionDeclSyntax(
        "func combine(_ count: Int, enabled: Bool) -> String { \"\" }"
    )
    let parser = SwiftFunctionSignatureParser(types: NodeTypeRegistry.standard)

    let signature = try parser.parse(function)

    #expect(signature.name == "combine")
    #expect(signature.callbackName == "__node_combine")
    #expect(signature.invocation == "combine(argument0Value, enabled: argument1Value)")
}

@Test func parserRejectsEffectfulFunctions() throws {
    let function = try FunctionDeclSyntax("func load() async throws -> String { \"\" }")
    let parser = SwiftFunctionSignatureParser(types: NodeTypeRegistry.standard)

    #expect(throws: (any Error).self) {
        try parser.parse(function)
    }
}
