import Testing
@testable import SwiftGreeting

@Test func greetingAddsWorld() {
    #expect(greeting(str: "Hello") == "Hello world")
}
