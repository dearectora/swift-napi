import SwiftSyntax
import SwiftSyntaxBuilder
import Testing
@testable import NodeAPIMacrosPlugin

@Test func peerGeneratorDependsOnReplaceableComponents() throws {
    let signature = NodeFunctionSignature(
        name: "value",
        parameters: [],
        returnEncoder: CustomReturnEncoder()
    )
    let generator = NodeFunctionPeerGenerator(
        parser: StubParser(signature: signature),
        callbackGenerator: StubCallbackGenerator()
    )
    let function = try FunctionDeclSyntax("func ignored() -> String { \"\" }")

    let peers = try generator.peers(for: function).map(\.description)

    #expect(peers == ["func callbackStub() {}"])
}

private struct StubParser: NodeFunctionSignatureParsing {
    let signature: NodeFunctionSignature

    func parse(_ function: FunctionDeclSyntax) throws -> NodeFunctionSignature {
        signature
    }
}

private struct StubCallbackGenerator: NodeCallbackGenerating {
    func callback(for signature: NodeFunctionSignature) -> DeclSyntax {
        DeclSyntax(stringLiteral: "func callbackStub() {}")
    }
}

private struct CustomReturnEncoder: NodeReturnEncoding {
    let swiftNames: Set<String> = ["Custom"]

    func outputCreation(invocation: String) -> String {
        invocation
    }
}
