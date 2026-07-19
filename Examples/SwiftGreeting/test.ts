import { greeting } from "./index.ts";

const result = greeting("Hello");

if (result !== "Hello world") {
    throw new Error(`Expected "Hello world", received "${result}"`);
}

console.log(result);
