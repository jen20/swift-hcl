import Testing

// Internal declaration used: CtyValue.numberOperation, because the test
// checks that the helper passes on an error that the operation throws.
@testable import Cty

@Suite struct NumberOperationInternalTests {
  @Test("a throwing operation body passes its error on")
  func throwingBody() {
    #expect(throws: CtyError("no result")) {
      try CtyValue.numberOperation(.number(1), .number(2).marked(1)) { _, _ in
        throw CtyError("no result")
      }
    }
  }

  @Test("a throwing operation body is not run for unknown operands")
  func throwingBodyUnknown() throws {
    let result = try CtyValue.numberOperation(.unknown(.number).marked(1), .number(2)) { _, _ in
      throw CtyError("no result")
    }
    #expect(result.isMarked)
    #expect(!result.isKnown)
    #expect(!result.unmarked().value.range.canBeNull)
  }
}
