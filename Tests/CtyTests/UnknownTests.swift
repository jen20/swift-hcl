// These tests check the public constructors of unknown values.

import Cty
import Testing

@Suite struct UnknownTests {
  @Test func unknownValueOfAType() {
    let value = CtyValue.unknown(.string)
    #expect(value.type == .string)
    #expect(!value.isKnown)
    #expect(!value.isNull)
    #expect(value == .unknown(.string))
    #expect(value != .null(.string))
  }

  @Test func dynamicValue() {
    #expect(CtyValue.dynamic.type == .dynamic)
    #expect(!CtyValue.dynamic.isKnown)
    #expect(CtyValue.dynamic == .unknown(.dynamic))
  }
}
