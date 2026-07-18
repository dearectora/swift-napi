# Swift greeting for Bun via Node-API

The repository contains two Swift packages:

- `SwiftGreeting` is the root package with the application function.
- `NodeAPIMacros` is a separate package that provides `@NodeFunction` and the
  generated Node-API bridge. It vendors the complete official Node.js 22.23.0
  Node-API header set instead of maintaining custom C declarations.

The whole native implementation in
`Sources/SwiftGreeting/SwiftGreeting.swift` is:

```swift
import NodeAPIMacro

@NodeFunction
public func greeting(str: String) -> String {
    "\(str) world"
}
```

Build and run it with Bun:

```sh
bun run build
bun test.ts
```

Expected output:

```text
Hello world
```

`@NodeFunction` generates the Node-API callback and module registration during
compilation. `index.ts` is the TypeScript-facing API. The build script compiles
the Swift dynamic library and copies it to `native/swift_greeting.node`, the
extension used by Node-API addons.

The macro supports multiple `String`, `Bool`, `Int`, `Int32`, `Int64`,
`UInt32`, `Double`, and `Float` parameters and return values, plus `Void`
returns.
