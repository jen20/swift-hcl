// Tests of the conversion functions. Each wanted result is that of go-cty
// v1.19.0 with Go 1.27.

import Cty
import CtyStdlib
import Testing

@Test func makeToFunctionDescribesTheType() {
  #expect(
    CtyFunction.converting(to: .list(.dynamic)).description
      == "Converts the given value to list of dynamic, or raises an error if that conversion is impossible."
  )
}

@Test func makeToFunctionErrorsNameTheArgument() throws {
  do {
    _ = try CtyFunction.converting(to: .bool).call([.string("a")])
    Issue.record("succeeded; want error")
  } catch let error as CtyFunction.ArgumentError {
    #expect(error.index == 0)
  }
  #expect(
    errorMessage { try CtyFunction.converting(to: .tuple([.string])).call([.emptyTuple]) }
      == "incompatible tuple type for conversion: tuple required")
}

@Test func assertNotNull() throws {
  #expect(try CtyFunction.assertNotNull(.string("a")) == .string("a"))
  #expect(
    try CtyFunction.assertNotNull(.unknown(.string)) == CtyValue.unknown(.string).refinedAsNotNull()
  )
  #expect(
    errorMessage { try CtyFunction.assertNotNull(.null(.string)) } == "argument must not be null")
}
