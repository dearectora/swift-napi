# NodeAPIMacros

This package provides the `@NodeFunction` Swift macro and exposes the complete
official Node-API C headers to generated Swift code.

The files in `Sources/CNodeAPI/include` are copied unchanged from the official
Node.js 22.23.0 distribution:

- `node_api.h`
- `node_api_types.h`
- `js_native_api.h`
- `js_native_api_types.h`

Node.js is distributed under the MIT license; its license text is included in
this package as `LICENSE.node`.

## Supported Swift types

`@NodeFunction` supports multiple parameters using these scalar types:

- `String`
- `Bool`
- `Int`, `Int32`, `Int64`
- `UInt32`
- `Double`, `Float`

The same types can be returned. A function may also return `Void`. JavaScript
numbers are converted through the matching Node-API numeric functions.
