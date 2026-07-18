import NodeAPIMacro

@NodeFunction
public func greeting(str: String) -> String {
    "\(str) world"
}
