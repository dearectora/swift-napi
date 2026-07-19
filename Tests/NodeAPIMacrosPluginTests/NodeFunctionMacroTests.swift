import SwiftSyntax
import SwiftSyntaxBuilder
import Testing
@testable import NodeAPIMacrosPlugin

@Test func generatesGettersForBasicArgumentTypes() throws {
    let function = try FunctionDeclSyntax("""
        func convert(
            string: String,
            bool: Bool,
            int: Int,
            int32: Int32,
            int64: Int64,
            uint32: UInt32,
            double: Double,
            float: Float
        ) -> String { "" }
        """)

    let source = try generatedSource(for: function)

    #expect(source.contains("napi_get_value_string_utf8"))
    #expect(source.contains("napi_get_value_bool"))
    #expect(source.contains("napi_get_value_int32"))
    #expect(source.contains("napi_get_value_int64"))
    #expect(source.contains("napi_get_value_uint32"))
    #expect(source.contains("napi_get_value_double"))
    #expect(source.contains("argumentCount == 8"))
    #expect(source.contains("convert(string: argument0Value, bool: argument1Value"))
}

@Test(arguments: [
    ("Bool", "napi_get_boolean"),
    ("Int", "napi_create_int64"),
    ("Int32", "napi_create_int32"),
    ("Int64", "napi_create_int64"),
    ("UInt32", "napi_create_uint32"),
    ("Double", "napi_create_double"),
    ("Float", "napi_create_double"),
    ("Void", "napi_get_undefined")
])
func generatesCreatorForBasicReturnType(type: String, api: String) throws {
    let function = try FunctionDeclSyntax("func value() -> \(raw: type) {}")
    let source = try generatedSource(for: function)
    #expect(source.contains(api))
}

@Test func supportsUnlabeledArguments() throws {
    let function = try FunctionDeclSyntax("func negate(_ value: Bool) -> Bool { !value }")
    let source = try generatedSource(for: function)
    #expect(source.contains("negate(argument0Value)"))
}

@Test func rejectsUnsupportedTypes() throws {
    let function = try FunctionDeclSyntax(
        "func unsupported(transform: (Int) -> Int) -> String { \"\" }"
    )

    #expect(throws: (any Error).self) {
        try NodeFunctionMacro.peers(for: function)
    }
}

@Test func generatesCodableStructureBridgeForArgumentsAndReturns() throws {
    let function = try FunctionDeclSyntax(
        "func update(profile: Profile) -> Profile { profile }"
    )

    let source = try generatedSource(for: function)

    #expect(source.contains("NodeCodableBridge.decode"))
    #expect(source.contains("Profile.self"))
    #expect(source.contains("NodeCodableBridge.encode(output, in: env)"))
    #expect(source.contains("update(profile: argument0Value)"))
}

@Test func rejectsVoidArguments() throws {
    let function = try FunctionDeclSyntax("func unsupported(value: Void) -> String { \"\" }")

    #expect(throws: (any Error).self) {
        try NodeFunctionMacro.peers(for: function)
    }
}

private func generatedSource(for function: FunctionDeclSyntax) throws -> String {
    try NodeFunctionMacro.peers(for: function)
        .map(\.description)
        .joined(separator: "\n")
}
