import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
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
        guard function.signature.effectSpecifiers == nil else {
            throw NodeFunctionError.asyncAndThrowingUnsupported
        }

        let parameters = function.signature.parameterClause.parameters
        let parameterTypes = try parameters.map { parameter in
            let typeName = parameter.type.trimmedDescription
            let type = try NodeValueType(swiftName: typeName)
            guard type != .void else {
                throw NodeFunctionError.unsupportedType("Void argument")
            }
            return type
        }
        let returnType = try NodeValueType(
            swiftName: function.signature.returnClause?.type.trimmedDescription ?? "Void"
        )

        let functionName = function.name.text
        let callbackName = "__node_\(functionName)"
        let registerName = "__nodeRegister_\(functionName)"
        let nameLength = functionName.utf8.count

        let argumentReads = parameterTypes.enumerated().map { index, type in
            type.argumentRead(index: index)
        }.joined(separator: "\n\n")

        let callArguments = zip(parameters, parameterTypes.indices).map { parameter, index in
            let label = parameter.firstName.text
            return label == "_" ? "argument\(index)Value" : "\(label): argument\(index)Value"
        }.joined(separator: ", ")

        let invocation = "\(functionName)(\(callArguments))"
        let outputCreation = returnType.outputCreation(invocation: invocation)
        let expectedArguments = parameters.count

        let callbackSource = """
        private func \(callbackName)(
            _ env: napi_env?,
            _ info: napi_callback_info?
        ) -> napi_value? {
            func typeError(_ message: String) -> napi_value? {
                _ = message.withCString { pointer in
                    napi_throw_type_error(env, nil, pointer)
                }
                return nil
            }

            var argumentCount = 0
            guard
                napi_get_cb_info(env, info, &argumentCount, nil, nil, nil) == napi_ok,
                argumentCount == \(expectedArguments)
            else {
                return typeError("\(functionName) expects \(expectedArguments) argument(s)")
            }

            var arguments = [napi_value?](repeating: nil, count: argumentCount)
            let infoStatus = arguments.withUnsafeMutableBufferPointer { buffer in
                napi_get_cb_info(env, info, &argumentCount, buffer.baseAddress, nil, nil)
            }
            guard infoStatus == napi_ok else { return nil }

        \(argumentReads)

        \(outputCreation)
        }
        """

        let registrationSource = """
        @_cdecl("napi_register_module_v1")
        public func \(registerName)(
            _ env: napi_env?,
            _ exports: napi_value?
        ) -> napi_value? {
            var function: napi_value?

            let status = "\(functionName)".withCString { name in
                napi_create_function(
                    env,
                    name,
                    \(nameLength),
                    \(callbackName),
                    nil,
                    &function
                )
            }

            guard status == napi_ok, let function else { return nil }

            _ = "\(functionName)".withCString { name in
                napi_set_named_property(env, exports, name, function)
            }

            return exports
        }
        """

        return [
            DeclSyntax(stringLiteral: callbackSource),
            DeclSyntax(stringLiteral: registrationSource)
        ]
    }
}

private enum NodeValueType: Equatable {
    case string
    case bool
    case int
    case int32
    case int64
    case uint32
    case double
    case float
    case void

    init(swiftName: String) throws {
        switch swiftName {
        case "String": self = .string
        case "Bool": self = .bool
        case "Int": self = .int
        case "Int32": self = .int32
        case "Int64": self = .int64
        case "UInt32": self = .uint32
        case "Double": self = .double
        case "Float": self = .float
        case "Void", "()": self = .void
        default: throw NodeFunctionError.unsupportedType(swiftName)
        }
    }

    func argumentRead(index: Int) -> String {
        let argument = "argument\(index)"

        switch self {
        case .string:
            return """
                guard let \(argument) = arguments[\(index)] else { return nil }
                var \(argument)Length = 0
                guard napi_get_value_string_utf8(env, \(argument), nil, 0, &\(argument)Length) == napi_ok else {
                    return typeError("Argument \(index + 1) must be String")
                }
                var \(argument)Buffer = [CChar](repeating: 0, count: \(argument)Length + 1)
                let \(argument)Status = \(argument)Buffer.withUnsafeMutableBufferPointer { buffer in
                    napi_get_value_string_utf8(
                        env,
                        \(argument),
                        buffer.baseAddress,
                        buffer.count,
                        &\(argument)Length
                    )
                }
                guard \(argument)Status == napi_ok else { return nil }
                let \(argument)Bytes = \(argument)Buffer.prefix(\(argument)Length).map { UInt8(bitPattern: $0) }
                let \(argument)Value = String(decoding: \(argument)Bytes, as: UTF8.self)
                """
        case .bool:
            return scalarRead(index: index, swiftType: "Bool", initialValue: "false", getter: "napi_get_value_bool")
        case .int:
            return scalarRead(index: index, swiftType: "Int64", initialValue: "0", getter: "napi_get_value_int64")
                + "\n    let \(argument)Value = Int(\(argument)RawValue)"
        case .int32:
            return scalarRead(index: index, swiftType: "Int32", initialValue: "0", getter: "napi_get_value_int32")
        case .int64:
            return scalarRead(index: index, swiftType: "Int64", initialValue: "0", getter: "napi_get_value_int64")
        case .uint32:
            return scalarRead(index: index, swiftType: "UInt32", initialValue: "0", getter: "napi_get_value_uint32")
        case .double:
            return scalarRead(index: index, swiftType: "Double", initialValue: "0", getter: "napi_get_value_double")
        case .float:
            return scalarRead(index: index, swiftType: "Double", initialValue: "0", getter: "napi_get_value_double")
                + "\n    let \(argument)Value = Float(\(argument)RawValue)"
        case .void:
            return "return typeError(\"Void cannot be used as an argument\")"
        }
    }

    private func scalarRead(
        index: Int,
        swiftType: String,
        initialValue: String,
        getter: String
    ) -> String {
        let argument = "argument\(index)"
        let finalAssignment = self == .int || self == .float
            ? ""
            : "\n    let \(argument)Value = \(argument)RawValue"

        return """
            guard let \(argument) = arguments[\(index)] else { return nil }
            var \(argument)RawValue: \(swiftType) = \(initialValue)
            guard \(getter)(env, \(argument), &\(argument)RawValue) == napi_ok else {
                return typeError("Argument \(index + 1) has an incompatible type")
            }\(finalAssignment)
            """
    }

    func outputCreation(invocation: String) -> String {
        switch self {
        case .string:
            return """
                let output = \(invocation)
                var result: napi_value?
                let status = output.utf8CString.withUnsafeBufferPointer { buffer in
                    napi_create_string_utf8(env, buffer.baseAddress, buffer.count - 1, &result)
                }
                return status == napi_ok ? result : nil
                """
        case .bool:
            return scalarOutput(invocation: invocation, creator: "napi_get_boolean", conversion: "")
        case .int:
            return scalarOutput(invocation: invocation, creator: "napi_create_int64", conversion: "Int64")
        case .int32:
            return scalarOutput(invocation: invocation, creator: "napi_create_int32", conversion: "")
        case .int64:
            return scalarOutput(invocation: invocation, creator: "napi_create_int64", conversion: "")
        case .uint32:
            return scalarOutput(invocation: invocation, creator: "napi_create_uint32", conversion: "")
        case .double:
            return scalarOutput(invocation: invocation, creator: "napi_create_double", conversion: "")
        case .float:
            return scalarOutput(invocation: invocation, creator: "napi_create_double", conversion: "Double")
        case .void:
            return """
                \(invocation)
                var result: napi_value?
                return napi_get_undefined(env, &result) == napi_ok ? result : nil
                """
        }
    }

    private func scalarOutput(invocation: String, creator: String, conversion: String) -> String {
        let value = conversion.isEmpty ? "output" : "\(conversion)(output)"
        return """
            let output = \(invocation)
            var result: napi_value?
            return \(creator)(env, \(value), &result) == napi_ok ? result : nil
            """
    }
}

private enum NodeFunctionError: Error, CustomStringConvertible {
    case functionsOnly
    case asyncAndThrowingUnsupported
    case unsupportedType(String)

    var description: String {
        switch self {
        case .functionsOnly:
            return "@NodeFunction can only be attached to a function"
        case .asyncAndThrowingUnsupported:
            return "@NodeFunction does not support async or throwing functions"
        case .unsupportedType(let type):
            return "@NodeFunction does not support Swift type '\(type)'"
        }
    }
}

@main
struct NodeAPIMacrosPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [NodeFunctionMacro.self]
}
