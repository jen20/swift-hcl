// Tests of the general functions.

import Cty
import CtyStdlib
import Testing

@Test func notEqualIsTheOppositeOfEqual() throws {
  #expect(try CtyFunction.notEqual(.number(1), .number(2)) == .true)
  #expect(try CtyFunction.notEqual(.number(2), .number(2)) == .false)
  #expect(try CtyFunction.notEqual(.null(.number), .number(2)) == .true)
  #expect(
    try CtyFunction.notEqual(.number(1), .unknown(.number))
      == CtyValue.unknown(.bool).refinedAsNotNull())
}

@Test func coalesceWithOnlyNullsFails() {
  #expect(throws: CtyError("no non-null arguments")) {
    try CtyFunction.coalesce(.null(.string), .null(.string))
  }
}

@Test func coalesceWithoutArgumentsFails() {
  #expect(throws: CtyError("all arguments must have the same type")) {
    try CtyFunction.coalesce()
  }
}

@Test func coalesceOfTypesThatDoNotUnifyFails() {
  #expect(throws: CtyError("all arguments must have the same type")) {
    try CtyFunction.coalesce(.string("a"), .list([.string("b")]))
  }
}
