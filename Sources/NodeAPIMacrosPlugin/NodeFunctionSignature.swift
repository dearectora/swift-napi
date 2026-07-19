import SwiftSyntax

struct NodeFunctionSignature {
    let name: String
    let parameters: [NodeFunctionParameter]
    let returnEncoder: any NodeReturnEncoding

    var callbackName: String { "__node_\(name)" }

    var invocation: String {
        let arguments = parameters.map { parameter in
            parameter.label == "_"
                ? parameter.valueName
                : "\(parameter.label): \(parameter.valueName)"
        }.joined(separator: ", ")
        return "\(name)(\(arguments))"
    }
}

struct NodeFunctionParameter {
    let label: String
    let index: Int
    let decoder: any NodeArgumentDecoding

    var valueName: String { "argument\(index)Value" }
}

protocol NodeFunctionSignatureParsing {
    func parse(_ function: FunctionDeclSyntax) throws -> NodeFunctionSignature
}

struct SwiftFunctionSignatureParser: NodeFunctionSignatureParsing {
    private let types: any NodeTypeResolving

    init(types: any NodeTypeResolving) {
        self.types = types
    }

    func parse(_ function: FunctionDeclSyntax) throws -> NodeFunctionSignature {
        guard function.signature.effectSpecifiers == nil else {
            throw NodeFunctionError.asyncAndThrowingUnsupported
        }

        let parameters = try function.signature.parameterClause.parameters.enumerated().map {
            index,
            parameter in
            let typeName = parameter.type.trimmedDescription
            return NodeFunctionParameter(
                label: parameter.firstName.text,
                index: index,
                decoder: try types.argumentDecoder(for: typeName)
            )
        }

        let returnName = function.signature.returnClause?.type.trimmedDescription ?? "Void"
        return NodeFunctionSignature(
            name: function.name.text,
            parameters: parameters,
            returnEncoder: try types.returnEncoder(for: returnName)
        )
    }
}

enum NodeFunctionError: Error, CustomStringConvertible {
    case functionsOnly
    case asyncAndThrowingUnsupported
    case unsupportedType(String)
    case unsupportedArgumentType(String)

    var description: String {
        switch self {
        case .functionsOnly:
            return "@NodeFunction can only be attached to a function"
        case .asyncAndThrowingUnsupported:
            return "@NodeFunction does not support async or throwing functions"
        case .unsupportedType(let type):
            return "@NodeFunction does not support Swift type '\(type)'"
        case .unsupportedArgumentType(let type):
            return "@NodeFunction does not support '\(type)' as an argument"
        }
    }
}
