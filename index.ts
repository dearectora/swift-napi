import { createRequire } from "node:module";

type SwiftGreetingAddon = {
    greeting(value: string): string;
};

const require = createRequire(import.meta.url);
const nativeAddon = require("./native/swift_greeting.node") as SwiftGreetingAddon;

export function greeting(str: string): string {
    return nativeAddon.greeting(str);
}
