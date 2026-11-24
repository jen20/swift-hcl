import Testing

// Internal declaration used: CtyValue.liftedOperation, because the test
// checks the result type of an unknown result that no public operation
// can choose.
@testable import Cty

@Suite struct LiftedOperationInternalTests {
  @Test("an unknown operand gives an unknown result of the returned type")
  func unknownResultType() {
    let result = CtyValue.liftedOperation(
      [.unknown(.number).marked(1), .number(2)], required: .number, returning: .bool
    ) { _ in
      Issue.record("the known body ran")
      return .false
    }
    #expect(result.isMarked)
    #expect(!result.isKnown)
    #expect(result.type == .bool)
    #expect(!result.unmarked().value.range.canBeNull)
  }

  @Test("known operands reach the body without their marks")
  func knownOperands() {
    var bodyOperands: [CtyValue] = []
    let result = CtyValue.liftedOperation(
      [.bool(true).marked(1), .bool(false)], required: .bool, returning: .bool
    ) { values in
      bodyOperands = values
      return .bool(values[0].boolValue && values[1].boolValue)
    }
    #expect(bodyOperands == [.true, .false])
    #expect(result == CtyValue.false.marked(1))
  }
}
