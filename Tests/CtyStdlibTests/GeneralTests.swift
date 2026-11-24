import Cty
import CtyStdlib
import Testing

@Test(
  "TestEqual",
  arguments: [
    Binary(.number(1), .number(2), .false),
    Binary(.number(2), .number(2), .true),
    Binary(.null(.number), .null(.number), .true),
    Binary(.number(2), .null(.number), .false),
    Binary(.number(1), .unknown(.number), CtyValue.unknown(.bool).refinedAsNotNull()),
    Binary(.unknown(.number), .unknown(.number), CtyValue.unknown(.bool).refinedAsNotNull()),
    Binary(.number(1), .dynamic, CtyValue.unknown(.bool).refinedAsNotNull()),
    Binary(.dynamic, .dynamic, CtyValue.unknown(.bool).refinedAsNotNull()),
  ])
func equal(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.equal(test.a, test.b)
  }
}

@Test(
  "TestCoalesce",
  arguments: [
    Variadic([.true], .true),
    Variadic([.null(.bool), .true], .true),
    Variadic([.null(.bool), .false], .false),
    Variadic([.null(.bool), .false, .string("hello")], .string("false")),
    Variadic([.true, .unknown(.bool)], .true),
    Variadic([.unknown(.bool), .true], CtyValue.unknown(.bool).refinedAsNotNull()),
    Variadic([.unknown(.bool), .string("hello")], CtyValue.unknown(.string).refinedAsNotNull()),
    Variadic([.dynamic, .true], CtyValue.unknown(.bool).refinedAsNotNull()),
    Variadic([.dynamic], .dynamic),
  ])
func coalesce(_ test: Variadic) {
  expectResult(test.want) {
    try CtyFunction.coalesce.call(test.values)
  }
}
