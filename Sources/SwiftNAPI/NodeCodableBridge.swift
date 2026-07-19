import Foundation

/// Converts `Codable` Swift values to and from ordinary JavaScript values.
public enum NodeCodableBridge {
    public static func decode<Value: Decodable>(
        _ type: Value.Type,
        from value: napi_value?,
        in environment: napi_env?
    ) throws -> Value {
        let json = try stringify(value, in: environment)
        return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    public static func encode<Value: Encodable>(
        _ value: Value,
        in environment: napi_env?
    ) throws -> napi_value? {
        let data = try JSONEncoder().encode(value)
        guard let json = String(data: data, encoding: .utf8) else {
            throw NodeCodableBridgeError.invalidUTF8
        }
        return try parse(json, in: environment)
    }

    private static func stringify(
        _ value: napi_value?,
        in environment: napi_env?
    ) throws -> String {
        guard let environment, let value else {
            throw NodeCodableBridgeError.invalidNodeValue
        }
        let json = try jsonObject(in: environment)
        let stringify = try namedProperty("stringify", of: json, in: environment)
        var result: napi_value?
        let arguments: [napi_value?] = [value]
        let status = arguments.withUnsafeBufferPointer { buffer in
            napi_call_function(
                environment,
                json,
                stringify,
                buffer.count,
                buffer.baseAddress,
                &result
            )
        }
        guard status == napi_ok, let result else {
            throw NodeCodableBridgeError.nodeAPI(status)
        }
        return try string(from: result, in: environment)
    }

    private static func parse(
        _ jsonString: String,
        in environment: napi_env?
    ) throws -> napi_value? {
        guard let environment else {
            throw NodeCodableBridgeError.invalidNodeValue
        }
        let json = try jsonObject(in: environment)
        let parse = try namedProperty("parse", of: json, in: environment)
        var stringValue: napi_value?
        let createStatus = jsonString.utf8CString.withUnsafeBufferPointer { buffer in
            napi_create_string_utf8(
                environment,
                buffer.baseAddress,
                buffer.count - 1,
                &stringValue
            )
        }
        guard createStatus == napi_ok, let stringValue else {
            throw NodeCodableBridgeError.nodeAPI(createStatus)
        }

        var result: napi_value?
        let arguments: [napi_value?] = [stringValue]
        let status = arguments.withUnsafeBufferPointer { buffer in
            napi_call_function(
                environment,
                json,
                parse,
                buffer.count,
                buffer.baseAddress,
                &result
            )
        }
        guard status == napi_ok else {
            throw NodeCodableBridgeError.nodeAPI(status)
        }
        return result
    }

    private static func jsonObject(in environment: napi_env) throws -> napi_value {
        var global: napi_value?
        let status = napi_get_global(environment, &global)
        guard status == napi_ok, let global else {
            throw NodeCodableBridgeError.nodeAPI(status)
        }
        return try namedProperty("JSON", of: global, in: environment)
    }

    private static func namedProperty(
        _ name: String,
        of object: napi_value,
        in environment: napi_env
    ) throws -> napi_value {
        var result: napi_value?
        let status = name.withCString { pointer in
            napi_get_named_property(environment, object, pointer, &result)
        }
        guard status == napi_ok, let result else {
            throw NodeCodableBridgeError.nodeAPI(status)
        }
        return result
    }

    private static func string(
        from value: napi_value,
        in environment: napi_env
    ) throws -> String {
        var length = 0
        var status = napi_get_value_string_utf8(environment, value, nil, 0, &length)
        guard status == napi_ok else {
            throw NodeCodableBridgeError.nodeAPI(status)
        }
        var buffer = [CChar](repeating: 0, count: length + 1)
        status = buffer.withUnsafeMutableBufferPointer { pointer in
            napi_get_value_string_utf8(
                environment,
                value,
                pointer.baseAddress,
                pointer.count,
                &length
            )
        }
        guard status == napi_ok else {
            throw NodeCodableBridgeError.nodeAPI(status)
        }
        return String(decoding: buffer.prefix(length).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

public enum NodeCodableBridgeError: Error {
    case invalidNodeValue
    case invalidUTF8
    case nodeAPI(napi_status)
}
