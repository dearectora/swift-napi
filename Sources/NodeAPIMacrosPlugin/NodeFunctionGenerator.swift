import SwiftSyntax

protocol NodeCallbackGenerating {
    func callback(for signature: NodeFunctionSignature) -> DeclSyntax
}

protocol NodeFunctionPeerGenerating {
    func peers(for function: FunctionDeclSyntax) throws -> [DeclSyntax]
}

struct NodeFunctionPeerGenerator: NodeFunctionPeerGenerating {
    private let parser: any NodeFunctionSignatureParsing
    private let callbackGenerator: any NodeCallbackGenerating

    init(
        parser: any NodeFunctionSignatureParsing,
        callbackGenerator: any NodeCallbackGenerating
    ) {
        self.parser = parser
        self.callbackGenerator = callbackGenerator
    }

    func peers(for function: FunctionDeclSyntax) throws -> [DeclSyntax] {
        let signature = try parser.parse(function)
        return [callbackGenerator.callback(for: signature)]
    }
}

struct NodeCallbackGenerator: NodeCallbackGenerating {
    func callback(for signature: NodeFunctionSignature) -> DeclSyntax {
        let argumentReads = signature.parameters.map { parameter in
            parameter.decoder.argumentRead(index: parameter.index)
        }.joined(separator: "\n\n")

        let output = signature.returnEncoder.outputCreation(invocation: signature.invocation)
        let source = """
        func \(signature.callbackName)(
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
                argumentCount == \(signature.parameters.count)
            else {
                return typeError("\(signature.name) expects \(signature.parameters.count) argument(s)")
            }

            var arguments = [napi_value?](repeating: nil, count: argumentCount)
            let infoStatus = arguments.withUnsafeMutableBufferPointer { buffer in
                napi_get_cb_info(env, info, &argumentCount, buffer.baseAddress, nil, nil)
            }
            guard infoStatus == napi_ok else { return nil }

        \(argumentReads)

        \(output)
        }
        """
        return DeclSyntax(stringLiteral: source)
    }
}
