import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

public struct NodeFunctionMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let function = declaration.as(FunctionDeclSyntax.self) else {
            throw NodeFunctionError.functionsOnly
        }

        return try peers(for: function)
    }

    static func peers(for function: FunctionDeclSyntax) throws -> [DeclSyntax] {
        let generator = NodeFunctionPeerGenerator(
            parser: SwiftFunctionSignatureParser(types: NodeTypeRegistry.standard),
            callbackGenerator: NodeCallbackGenerator()
        )
        return try generator.peers(for: function)
    }
}

@main
struct NodeAPIMacrosPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [NodeFunctionMacro.self]
}
