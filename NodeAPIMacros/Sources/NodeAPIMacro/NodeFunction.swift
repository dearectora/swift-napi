@_exported import CNodeAPI

@attached(peer, names: prefixed(__node_), prefixed(__nodeRegister_))
public macro NodeFunction() = #externalMacro(
    module: "NodeAPIMacrosPlugin",
    type: "NodeFunctionMacro"
)
