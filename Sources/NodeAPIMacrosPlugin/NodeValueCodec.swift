protocol NodeArgumentDecoding {
    var swiftNames: Set<String> { get }
    func argumentRead(index: Int) -> String
}

protocol NodeReturnEncoding {
    var swiftNames: Set<String> { get }
    func outputCreation(invocation: String) -> String
}

protocol NodeTypeResolving {
    func argumentDecoder(for swiftName: String) throws -> any NodeArgumentDecoding
    func returnEncoder(for swiftName: String) throws -> any NodeReturnEncoding
}

struct NodeTypeRegistry: NodeTypeResolving {
    private let argumentDecoders: [any NodeArgumentDecoding]
    private let returnEncoders: [any NodeReturnEncoding]

    init(
        argumentDecoders: [any NodeArgumentDecoding],
        returnEncoders: [any NodeReturnEncoding]
    ) {
        self.argumentDecoders = argumentDecoders
        self.returnEncoders = returnEncoders
    }

    func argumentDecoder(for swiftName: String) throws -> any NodeArgumentDecoding {
        if let decoder = argumentDecoders.first(where: { $0.swiftNames.contains(swiftName) }) {
            return decoder
        }
        guard CodableNodeValueCodec.supports(swiftName) else {
            throw NodeFunctionError.unsupportedArgumentType(swiftName)
        }
        return CodableNodeValueCodec(swiftName: swiftName)
    }

    func returnEncoder(for swiftName: String) throws -> any NodeReturnEncoding {
        if let encoder = returnEncoders.first(where: { $0.swiftNames.contains(swiftName) }) {
            return encoder
        }
        guard CodableNodeValueCodec.supports(swiftName) else {
            throw NodeFunctionError.unsupportedType(swiftName)
        }
        return CodableNodeValueCodec(swiftName: swiftName)
    }
}

struct CodableNodeValueCodec: NodeArgumentDecoding, NodeReturnEncoding {
    let swiftName: String
    var swiftNames: Set<String> { [swiftName] }

    static func supports(_ swiftName: String) -> Bool {
        !swiftName.isEmpty
            && swiftName != "Void"
            && swiftName != "()"
            && !swiftName.contains("->")
    }

    func argumentRead(index: Int) -> String {
        let argument = "argument\(index)"
        return """
            guard let \(argument) = arguments[\(index)] else { return nil }
            let \(argument)Value: \(swiftName)
            do {
                \(argument)Value = try NodeCodableBridge.decode(
                    \(swiftName).self,
                    from: \(argument),
                    in: env
                )
            } catch {
                return typeError("Argument \(index + 1) must be a valid \(swiftName) object")
            }
            """
    }

    func outputCreation(invocation: String) -> String {
        """
            let output = \(invocation)
            do {
                return try NodeCodableBridge.encode(output, in: env)
            } catch {
                return typeError("The return value must be a valid \(swiftName) object")
            }
            """
    }
}

extension NodeTypeRegistry {
    static var standard: NodeTypeRegistry {
        let scalars = [
            ScalarNodeValueCodec(
                swiftNames: ["Bool"],
                rawType: "Bool",
                initialValue: "false",
                getter: "napi_get_value_bool",
                creator: "napi_get_boolean"
            ),
            ScalarNodeValueCodec(
                swiftNames: ["Int"],
                rawType: "Int64",
                initialValue: "0",
                getter: "napi_get_value_int64",
                creator: "napi_create_int64",
                inputConversion: "Int",
                outputConversion: "Int64"
            ),
            ScalarNodeValueCodec(
                swiftNames: ["Int32"],
                rawType: "Int32",
                initialValue: "0",
                getter: "napi_get_value_int32",
                creator: "napi_create_int32"
            ),
            ScalarNodeValueCodec(
                swiftNames: ["Int64"],
                rawType: "Int64",
                initialValue: "0",
                getter: "napi_get_value_int64",
                creator: "napi_create_int64"
            ),
            ScalarNodeValueCodec(
                swiftNames: ["UInt32"],
                rawType: "UInt32",
                initialValue: "0",
                getter: "napi_get_value_uint32",
                creator: "napi_create_uint32"
            ),
            ScalarNodeValueCodec(
                swiftNames: ["Double"],
                rawType: "Double",
                initialValue: "0",
                getter: "napi_get_value_double",
                creator: "napi_create_double"
            ),
            ScalarNodeValueCodec(
                swiftNames: ["Float"],
                rawType: "Double",
                initialValue: "0",
                getter: "napi_get_value_double",
                creator: "napi_create_double",
                inputConversion: "Float",
                outputConversion: "Double"
            )
        ]
        let string = StringNodeValueCodec()
        var arguments: [any NodeArgumentDecoding] = [string]
        arguments.append(contentsOf: scalars)
        var returns: [any NodeReturnEncoding] = [string]
        returns.append(contentsOf: scalars)
        returns.append(VoidNodeReturnEncoder())
        return NodeTypeRegistry(argumentDecoders: arguments, returnEncoders: returns)
    }
}

struct StringNodeValueCodec: NodeArgumentDecoding, NodeReturnEncoding {
    let swiftNames: Set<String> = ["String"]

    func argumentRead(index: Int) -> String {
        let argument = "argument\(index)"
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
    }

    func outputCreation(invocation: String) -> String {
        """
            let output = \(invocation)
            var result: napi_value?
            let status = output.utf8CString.withUnsafeBufferPointer { buffer in
                napi_create_string_utf8(env, buffer.baseAddress, buffer.count - 1, &result)
            }
            return status == napi_ok ? result : nil
            """
    }
}

struct ScalarNodeValueCodec: NodeArgumentDecoding, NodeReturnEncoding {
    let swiftNames: Set<String>
    let rawType: String
    let initialValue: String
    let getter: String
    let creator: String
    let inputConversion: String?
    let outputConversion: String?

    init(
        swiftNames: Set<String>,
        rawType: String,
        initialValue: String,
        getter: String,
        creator: String,
        inputConversion: String? = nil,
        outputConversion: String? = nil
    ) {
        self.swiftNames = swiftNames
        self.rawType = rawType
        self.initialValue = initialValue
        self.getter = getter
        self.creator = creator
        self.inputConversion = inputConversion
        self.outputConversion = outputConversion
    }

    func argumentRead(index: Int) -> String {
        let argument = "argument\(index)"
        let value = inputConversion.map { "\($0)(\(argument)RawValue)" }
            ?? "\(argument)RawValue"
        return """
            guard let \(argument) = arguments[\(index)] else { return nil }
            var \(argument)RawValue: \(rawType) = \(initialValue)
            guard \(getter)(env, \(argument), &\(argument)RawValue) == napi_ok else {
                return typeError("Argument \(index + 1) has an incompatible type")
            }
            let \(argument)Value = \(value)
            """
    }

    func outputCreation(invocation: String) -> String {
        let value = outputConversion.map { "\($0)(output)" } ?? "output"
        return """
            let output = \(invocation)
            var result: napi_value?
            return \(creator)(env, \(value), &result) == napi_ok ? result : nil
            """
    }
}

struct VoidNodeReturnEncoder: NodeReturnEncoding {
    let swiftNames: Set<String> = ["Void", "()"]

    func outputCreation(invocation: String) -> String {
        """
            \(invocation)
            var result: napi_value?
            return napi_get_undefined(env, &result) == napi_ok ? result : nil
            """
    }
}
