import Cty
import CtyStdlib
import Testing

private let unknownBool = CtyValue.unknown(.bool).refinedAsNotNull()

@Test(
  "TestNot",
  arguments: [
    Unary(.true, .false),
    Unary(.false, .true),
    Unary(.unknown(.bool), unknownBool),
    Unary(.dynamic, unknownBool),
    Unary(CtyValue.true.marked(CtyMark(1)), CtyValue.false.marked(CtyMark(1))),
  ])
func not(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.not(test.input)
  }
}

private let andOrInputs: [(CtyValue, CtyValue)] = [
  (.false, .false), (.false, .true), (.true, .false), (.true, .true),
  (.true, .unknown(.bool)), (.unknown(.bool), .unknown(.bool)),
  (.true, .dynamic), (.dynamic, .dynamic),
]

@Test(
  "TestAnd",
  arguments: zip(
    andOrInputs,
    [CtyValue.false, .false, .false, .true, unknownBool, unknownBool, unknownBool, unknownBool]
  ).map { Binary($0.0, $0.1, $1) })
func and(_ test: Binary) {
  expectResult(test.want) { try CtyFunction.and(test.a, test.b) }
}

@Test(
  "TestOr",
  arguments: zip(
    andOrInputs,
    [CtyValue.false, .true, .true, .true, unknownBool, unknownBool, unknownBool, unknownBool]
  ).map { Binary($0.0, $0.1, $1) })
func or(_ test: Binary) {
  expectResult(test.want) { try CtyFunction.or(test.a, test.b) }
}
