// Tests of the set functions. go-cty v1.19.0 gives the same results.

import Cty
import CtyStdlib
import Testing

private let ab = try! CtyValue.set([.string("a"), .string("b")])

@Test func setHasElement() throws {
  #expect(try CtyFunction.setHasElement(ab, .string("a")) == .true)
  #expect(try CtyFunction.setHasElement(ab, .string("c")) == .false)
  #expect(try CtyFunction.setHasElement(ab, .number(1)) == .false)
  #expect(
    try CtyFunction.setHasElement(.set([.unknown(.string)]), .string("c"))
      == CtyValue.unknown(.bool).refinedAsNotNull())
}

@Test func setUnionOfIncompatibleSetsFails() {
  #expect {
    try CtyFunction.setUnion(ab, .set([.emptyList(of: .string)]))
  } throws: {
    "\($0)" == "given sets must all have compatible element types"
  }
}
