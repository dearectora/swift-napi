#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

swift build -c release
mkdir -p native

case "$(uname -s)" in
  Darwin) library=".build/release/libSwiftGreeting.dylib" ;;
  Linux)  library=".build/release/libSwiftGreeting.so" ;;
  *) echo "Unsupported platform: $(uname -s)" >&2; exit 1 ;;
esac

cp "$library" native/swift_greeting.node
echo "Built native/swift_greeting.node"
