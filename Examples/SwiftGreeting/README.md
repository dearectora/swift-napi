# SwiftGreeting example

This package demonstrates consuming SwiftNAPI from another Swift package.

Build the Node-API addon:

```sh
swift package --allow-writing-to-package-directory \
  build-node-addon --product SwiftGreeting
```

Run the TypeScript smoke test with Node.js:

```sh
node test.ts
```

Or with Bun:

```sh
bun test.ts
```
