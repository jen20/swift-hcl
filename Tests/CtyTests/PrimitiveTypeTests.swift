import Cty
import Testing

@Suite struct PrimitiveTypeTests {
  static let isPrimitiveTypeCases: [(CtyType, Bool)] = [
    (.string, true),
    (.number, true),
    (.bool, true),
    (.dynamic, false),
    (.list(.string), false),

    // Make sure our primitive constants are correctly constructed
    (CtyValue.true.type, true),
    (CtyValue.false.type, true),
    (CtyValue.zero.type, true),
    (CtyValue.positiveInfinity.type, true),
    (CtyValue.negativeInfinity.type, true),
  ]

  @Test("TestTypeIsPrimitiveType", arguments: isPrimitiveTypeCases.enumerated().map { $0 })
  func typeIsPrimitiveType(index: Int, test: (type: CtyType, want: Bool)) {
    #expect(test.type.isPrimitiveType == test.want, "type: \(test.type.debugDescription)")
  }
}
