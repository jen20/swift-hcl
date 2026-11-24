// Tests of the sequence functions: the errors and other cases. Each wanted
// result is from Go 1.27.

import Cty
import CtyStdlib
import Testing

@Test func concatErrorsAndUnknowns() throws {
  #expect(errorMessage { try CtyFunction.concat.call([]) } == "at least one argument is required")
  #expect(
    errorMessage { try CtyFunction.concat(.true) }
      == "all arguments must be lists or tuples; got bool")
  #expect(try CtyFunction.concat(.unknown(.list(.string)), .emptyTuple) == .dynamic)
  #expect(
    try CtyFunction.concat(.list([.true]), CtyValue.emptyTuple.marked("a"))
      == CtyValue.tuple([.true]).marked("a"))
  #expect(
    try CtyFunction.concat(CtyValue.unknown(.list(.string)).marked("a"), .list([.string("x")]))
      == CtyValue.unknown(.list(.string)).refinedAsNotNull())
}

@Test func rangeErrors() throws {
  #expect(
    errorMessage { try CtyFunction.range(.number(0), .number(5), .number(-1)) }
      == "end must be less than start when step is negative")
  #expect(
    errorMessage { try CtyFunction.range(.number(5), .number(0), .number(1)) }
      == "end must be greater than start when step is positive")
  let tooMany =
    "more than 1024 values were generated; either decrease the difference between start and end or use a smaller step"
  #expect(errorMessage { try CtyFunction.range(.number(0), .number(2000)) } == tooMany)
  // Only CtyValue.zero itself, or a copy of it, fails as a zero step.
  // Another zero makes values until the limit.
  #expect(
    errorMessage { try CtyFunction.range(.number(0), .number(5), .zero) }
      == "step must not be zero")
  #expect(
    errorMessage { try CtyFunction.range(.number(0), .number(5), CtyValue.zero.marked("m")) }
      == "step must not be zero")
  #expect(errorMessage { try CtyFunction.range(.number(0), .number(5), .number(0)) } == tooMany)
  #expect(try CtyFunction.range(.number(0), .number(0), .number(0)) == .emptyList(of: .number))
  #expect(
    errorMessage { try CtyFunction.range(.number(1), .number(2), .number(3), .number(4)) }
      == "must have one, two, or three arguments")
  #expect(
    errorMessage { try CtyFunction.range(.negativeInfinity, .positiveInfinity, .positiveInfinity) }
      == "can't compute sum of opposing infinities")
}
