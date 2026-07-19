import Testing
@testable import NodeAPIMacrosPlugin

@Test func registryCanBeExtendedWithoutChangingGenerators() throws {
    let registry = NodeTypeRegistry(
        argumentDecoders: [CustomDecoder()],
        returnEncoders: [CustomEncoder()]
    )

    let decoder = try registry.argumentDecoder(for: "Custom")
    let encoder = try registry.returnEncoder(for: "Custom")

    #expect(decoder.argumentRead(index: 2) == "decode-custom-2")
    #expect(encoder.outputCreation(invocation: "make()") == "encode-custom-make()")
}

@Test func voidIsOnlyAvailableAsReturnType() throws {
    let registry = NodeTypeRegistry.standard

    _ = try registry.returnEncoder(for: "Void")
    #expect(throws: (any Error).self) {
        try registry.argumentDecoder(for: "Void")
    }
}

private struct CustomDecoder: NodeArgumentDecoding {
    let swiftNames: Set<String> = ["Custom"]

    func argumentRead(index: Int) -> String {
        "decode-custom-\(index)"
    }
}

private struct CustomEncoder: NodeReturnEncoding {
    let swiftNames: Set<String> = ["Custom"]

    func outputCreation(invocation: String) -> String {
        "encode-custom-\(invocation)"
    }
}
