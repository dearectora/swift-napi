import SwiftNAPI

@NodeFunction
public func greeting(str: String) -> String {
    "\(str) world"
}
