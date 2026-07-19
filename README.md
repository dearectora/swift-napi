# SwiftNAPI

SwiftNAPI turns annotated functions in a Swift Package into a Node-API addon
that can be loaded by Bun or Node.js.

The package provides:

- `SwiftNAPI`: the public `@NodeFunction` macro and official Node-API headers.
- `SwiftNAPIBuildPlugin`: generates one Node-API module registry during every
  Swift build.
- `SwiftNAPIGenerator`: scans a target's top-level Swift functions.
- `BuildNodeAddonPlugin`: builds a dynamic library and packages it as a `.node`
  file.

## Add SwiftNAPI to a package

```swift
// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MyAddon",
    products: [
        .library(name: "MyAddon", type: .dynamic, targets: ["MyAddon"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/dearectora/swift-napi.git",
            branch: "main"
        )
    ],
    targets: [
        .target(
            name: "MyAddon",
            dependencies: [
                .product(name: "SwiftNAPI", package: "swift-napi")
            ],
            linkerSettings: [
                .unsafeFlags(
                    ["-Xlinker", "-undefined", "-Xlinker", "dynamic_lookup"],
                    .when(platforms: [.macOS])
                )
            ],
            plugins: [
                .plugin(name: "SwiftNAPIBuildPlugin", package: "swift-napi")
            ]
        )
    ]
)
```

The product must use `type: .dynamic`. On macOS, `dynamic_lookup` allows the
Node-API symbols to be resolved when Bun or Node.js loads the addon.

## Export Swift functions

```swift
import SwiftNAPI

@NodeFunction
public func greeting(str: String) -> String {
    "\(str) world"
}

@NodeFunction
public func sum(lhs: Int, rhs: Int) -> Int {
    lhs + rhs
}
```

`@NodeFunction` generates a callback for each function. The build plugin scans
all top-level functions in the target and generates one
`napi_register_module_v1` implementation that exports every callback.

Export names must be unique and `@NodeFunction` currently supports top-level,
non-async, non-throwing functions.

Supported parameter and return types:

- `String`
- `Bool`
- `Int`, `Int32`, `Int64`
- `UInt32`
- `Double`, `Float`
- `Void` as a return type

## Build a `.node` addon

Run the command plugin from the consuming package:

```sh
swift package --allow-writing-to-package-directory \
  build-node-addon --product MyAddon
```

The default build configuration is `release`. The result is:

```text
dist/MyAddon.node
```

Options:

```text
--product MyAddon
--configuration debug|release
--output custom-name.node
```

If the package contains exactly one dynamic library product, `--product` may be
omitted:

```sh
swift package --allow-writing-to-package-directory build-node-addon
```

The write permission is required because command plugins run in a sandbox and
the resulting addon is intentionally written into the package's `dist`
directory.

## Load from TypeScript

```typescript
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const addon = require("./dist/MyAddon.node") as {
    greeting(value: string): string;
    sum(lhs: number, rhs: number): number;
};

console.log(addon.greeting("Hello"));
console.log(addon.sum(20, 22));
```

Bun and Node.js both load Node-API addons through the `.node` extension.

## Development build

A regular build still works and runs `SwiftNAPIBuildPlugin`:

```sh
swift build
```

It produces the platform-native dynamic library in SwiftPM's build directory.
Use `build-node-addon` when a stable `.node` file in `dist` is needed.

## Example

`Examples/SwiftGreeting` is a standalone consumer package that depends on the
repository through a local package path:

```sh
cd Examples/SwiftGreeting
swift package --allow-writing-to-package-directory \
  build-node-addon --product SwiftGreeting
node test.ts
```

Expected output:

```text
Hello world
```

## Architecture

The implementation keeps build-system responsibilities separate:

- The macro validates a Swift signature and generates only its Node callback.
- Type codecs implement argument decoding and return-value encoding.
- The generator discovers exports and renders the single module registry.
- The build-tool plugin only declares the incremental generation command.
- The command plugin invokes SwiftPM, receives the built dynamic-library
  artifact, and copies it to `dist` with a `.node` extension.

The official Node.js 22.23.0 Node-API headers are vendored under
`Sources/CNodeAPI/include`. Their license is included as `LICENSE.node`.
