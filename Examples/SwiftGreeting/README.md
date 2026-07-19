# SwiftGreeting example

This package demonstrates consuming SwiftNAPI from another Swift package.

Build the Node-API addon:

```sh
swift package --allow-writing-to-package-directory \
  build-node-addon --product SwiftGreeting
```

Load the generated TypeScript module with Bun:

```sh
bun -e 'import { greeting } from "./dist/index.ts"; console.log(greeting("Hello"))'
```
