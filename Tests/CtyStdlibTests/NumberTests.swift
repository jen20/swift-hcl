import Cty
import CtyStdlib
import Testing

private let unknownNumber = CtyValue.unknown(.number).refinedAsNotNull()
private let unknownBool = CtyValue.unknown(.bool).refinedAsNotNull()

private func mustParseNumber(_ text: String) -> CtyValue {
  // The tests parse only valid numbers.
  try! CtyValue.number(parsing: text)
}

@Test(
  "TestAbsolute",
  arguments: [
    Unary(.number(15), .number(15)),
    Unary(.number(-15), .number(15)),
    Unary(.number(0), .number(0)),
    Unary(.positiveInfinity, .positiveInfinity),
    Unary(.negativeInfinity, .positiveInfinity),
    Unary(.unknown(.number), unknownNumber),
    Unary(.dynamic, unknownNumber),
  ])
func absolute(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.absolute(test.input)
  }
}

/// The unknown cases that the tests of the arithmetic functions share.
private let unknownArithmetic = [
  Binary(.number(1), .unknown(.number), unknownNumber),
  Binary(.unknown(.number), .unknown(.number), unknownNumber),
  Binary(.number(1), .dynamic, unknownNumber),
  Binary(.dynamic, .dynamic, unknownNumber),
]

@Test("TestAdd", arguments: [Binary(.number(1), .number(2), .number(3))] + unknownArithmetic)
func add(_ test: Binary) {
  expectResult(test.want) { try CtyFunction.add(test.a, test.b) }
}

@Test("TestSubtract", arguments: [Binary(.number(1), .number(2), .number(-1))] + unknownArithmetic)
func subtract(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.subtract(test.a, test.b)
  }
}

@Test("TestMultiply", arguments: [Binary(.number(5), .number(2), .number(10))] + unknownArithmetic)
func multiply(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.multiply(test.a, test.b)
  }
}

@Test(
  "TestDivide",
  arguments: [
    Binary(.number(5), .number(2), .number(2.5)),
    Binary(.number(5), .number(0), .positiveInfinity),
    Binary(.number(-5), .number(0), .negativeInfinity),
    Binary(.number(1), .positiveInfinity, .zero),
    Binary(.number(1), .negativeInfinity, .zero),
  ] + unknownArithmetic)
func divide(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.divide(test.a, test.b)
  }
}

@Test(
  "TestModulo",
  arguments: [
    Binary(.number(15), .number(10), .number(5)),
    Binary(.number(0), .number(0), .number(0)),
    Binary(.positiveInfinity, .number(1), .positiveInfinity),
    Binary(.negativeInfinity, .number(1), .negativeInfinity),
    Binary(.number(1), .positiveInfinity, .positiveInfinity),
  ] + unknownArithmetic)
func modulo(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.modulo(test.a, test.b)
  }
}

@Test(
  "TestNegate",
  arguments: [
    Unary(.number(15), .number(-15)),
    Unary(.unknown(.number), unknownNumber),
    Unary(.dynamic, unknownNumber),
  ])
func negate(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.negate(test.input)
  }
}

/// The unknown cases that the tests of the comparison functions share.
private let unknownComparison = [
  Binary(.number(1), .unknown(.number), unknownBool),
  Binary(.unknown(.number), .unknown(.number), unknownBool),
  Binary(.number(1), .dynamic, unknownBool),
  Binary(.dynamic, .dynamic, unknownBool),
]

@Test(
  "TestLessThan",
  arguments: [
    Binary(.number(1), .number(2), .true),
    Binary(.number(2), .number(1), .false),
    Binary(.number(2), .number(2), .false),
    Binary(.number(1), .unknown(.number), unknownBool),
    // Deduced from the refinement.
    Binary(
      .number(1),
      CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) }, .true),
  ] + unknownComparison.dropFirst())
func lessThan(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.lessThan(test.a, test.b)
  }
}

@Test(
  "TestLessThanOrEqualTo",
  arguments: [
    Binary(.number(1), .number(2), .true),
    Binary(.number(2), .number(1), .false),
    Binary(.number(2), .number(2), .true),
  ] + unknownComparison)
func lessThanOrEqualTo(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.lessThanOrEqualTo(test.a, test.b)
  }
}

@Test(
  "TestGreaterThan",
  arguments: [
    Binary(.number(1), .number(2), .false),
    Binary(.number(2), .number(1), .true),
    Binary(.number(2), .number(2), .false),
  ] + unknownComparison)
func greaterThan(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.greaterThan(test.a, test.b)
  }
}

@Test(
  "TestGreaterThanOrEqualTo",
  arguments: [
    Binary(.number(1), .number(2), .false),
    Binary(.number(2), .number(1), .true),
    Binary(.number(2), .number(2), .true),
  ] + unknownComparison)
func greaterThanOrEqualTo(_ test: Binary) {
  expectResult(test.want) {
    try CtyFunction.greaterThanOrEqualTo(test.a, test.b)
  }
}

@Test(
  "TestMin",
  arguments: [
    Variadic([.number(0)], .number(0)),
    Variadic([.number(-12)], .number(-12)),
    Variadic([.number(12)], .number(12)),
    Variadic([.number(-12), .number(0), .number(2)], .number(-12)),
    Variadic([.negativeInfinity, .number(0)], .negativeInfinity),
    Variadic([.positiveInfinity, .number(0)], .number(0)),
    Variadic([.negativeInfinity], .negativeInfinity),
    Variadic([.positiveInfinity, .unknown(.number)], unknownNumber),
    Variadic([.positiveInfinity, .dynamic], unknownNumber),
    Variadic([CtyValue.zero.marked(CtyMark(1)), .number(1)], CtyValue.zero.marked(CtyMark(1))),
  ])
func min(_ test: Variadic) {
  expectResult(test.want) { try CtyFunction.min.call(test.values) }
}

@Test(
  "TestMax",
  arguments: [
    Variadic([.number(0)], .number(0)),
    Variadic([.number(-12)], .number(-12)),
    Variadic([.number(12)], .number(12)),
    Variadic([.number(-12), .number(0), .number(2)], .number(2)),
    Variadic([.negativeInfinity, .number(0)], .number(0)),
    Variadic([.positiveInfinity, .number(0)], .positiveInfinity),
    Variadic([.negativeInfinity], .negativeInfinity),
    Variadic([.positiveInfinity, .unknown(.number)], unknownNumber),
    Variadic([.positiveInfinity, .dynamic], unknownNumber),
  ])
func max(_ test: Variadic) {
  expectResult(test.want) { try CtyFunction.max.call(test.values) }
}

/// The 60 nines, with or without `.7`, parsed at a precision of 64 bits
/// and rounded away from zero. Both give this number in go-cty. It is a
/// whole number, so Int gives it back.
private let sixtyNinesAt64Bits = "1000000000000000000086485709358482415298754521487419434336256"

/// The cases of TestInt, with their case names. The repeated case gets
/// `#01` at the end of its name. A name prints a 64-bit number with the
/// shortest text for 64 bits, which Swift cannot make from a decimal
/// string, so these names are literal.
private let intCases: [(id: String, test: Unary)] = {
  let tests = [
    Unary(.number(0), .number(0)),
    Unary(.number(1), .number(1)),
    Unary(.number(-1), .number(-1)),
    Unary(.number(1.3), .number(1)),
    Unary(.number(-1.7), .number(-1)),
    Unary(.number(-1.3), .number(-1)),
    Unary(.number(-1.7), .number(-1)),
  ]
  var seen: [String: Int] = [:]
  let named = tests.map { test in
    let name = test.input.debugDescription
    let count = seen[name, default: 0]
    seen[name] = count + 1
    return ("TestInt/\(name)\(count == 0 ? "" : "#0\(count)")", test)
  }
  return named + [
    (
      "TestInt/cty.NumberIntVal(1.0000000000000000001e+60)",
      Unary(mustParseNumber(sixtyNinesAt64Bits), mustParseNumber(sixtyNinesAt64Bits))
    ),
    (
      "TestInt/cty.NumberIntVal(-1.0000000000000000001e+60)",
      Unary(mustParseNumber("-" + sixtyNinesAt64Bits), mustParseNumber("-" + sixtyNinesAt64Bits))
    ),
  ]
}()

@Test("TestInt", arguments: intCases.map(\.id))
func int(_ id: String) {
  let test = intCases.first { $0.id == id }!.test
  expectResult(test.want) { try CtyFunction.int(test.input) }
}

@Test(
  "TestCeil",
  arguments: [
    UnaryOrError(.number(-1.8), .number(-1.0), false),
    UnaryOrError(.number(1.2), .number(2.0), false),
    UnaryOrError(.number(Double.infinity), .number(Double.infinity), false),
    UnaryOrError(.number(-Double.infinity), .number(-Double.infinity), false),
    UnaryOrError(
      mustParseNumber("99999999999999999999999999999999999999999999999999998.123"),
      mustParseNumber("99999999999999999999999999999999999999999999999999999"), false),
    UnaryOrError(
      mustParseNumber("-99999999999999999999999999999999999999999999999999998.123"),
      mustParseNumber("-99999999999999999999999999999999999999999999999999998"), false),
  ])
func ceil(_ test: UnaryOrError) {
  expectResultOrError(test.want, fails: test.fails) {
    try CtyFunction.ceil(test.input)
  }
}

@Test(
  "TestFloor",
  arguments: [
    UnaryOrError(.number(-1.8), .number(-2.0), false),
    UnaryOrError(.number(1.2), .number(1.0), false),
    UnaryOrError(.number(Double.infinity), .number(Double.infinity), false),
    UnaryOrError(.number(-Double.infinity), .number(-Double.infinity), false),
    UnaryOrError(
      mustParseNumber("99999999999999999999999999999999999999999999999999999.123"),
      mustParseNumber("99999999999999999999999999999999999999999999999999999"), false),
    UnaryOrError(
      mustParseNumber("-99999999999999999999999999999999999999999999999999998.123"),
      mustParseNumber("-99999999999999999999999999999999999999999999999999999"), false),
  ])
func floor(_ test: UnaryOrError) {
  expectResultOrError(
    test.want, fails: test.fails
  ) {
    try CtyFunction.floor(test.input)
  }
}

@Test(
  "TestLog",
  arguments: [
    BinaryOrError(.number(1.0), .number(10.0), .number(0.0), false),
    BinaryOrError(.number(10.0), .number(10.0), .number(1.0), false),
    BinaryOrError(.number(0.0), .number(10.0), .negativeInfinity, false),
    // The result is -0, and the case gives +0. The two are equal.
    BinaryOrError(.number(10.0), .number(0.0), .number(0.0), false),
  ])
func log(_ test: BinaryOrError) {
  expectResultOrError(test.want, fails: test.fails) {
    try CtyFunction.log(test.a, test.b)
  }
}

@Test(
  "TestPow",
  arguments: [
    BinaryOrError(.number(1.0), .number(0.0), .number(1.0), false),
    BinaryOrError(.number(1.0), .number(1.0), .number(1.0), false),
    BinaryOrError(.number(2.0), .number(0.0), .number(1.0), false),
    BinaryOrError(.number(2.0), .number(1.0), .number(2.0), false),
    BinaryOrError(.number(3.0), .number(2.0), .number(9.0), false),
    BinaryOrError(.number(-3.0), .number(2.0), .number(9.0), false),
    BinaryOrError(.number(2.0), .number(-2.0), .number(0.25), false),
    BinaryOrError(.number(0.0), .number(2.0), .number(0.0), false),
  ])
func pow(_ test: BinaryOrError) {
  expectResultOrError(test.want, fails: test.fails) {
    try CtyFunction.pow(test.a, test.b)
  }
}

@Test(
  "TestSignum",
  arguments: [
    UnaryOrError(.number(0.0), .number(0.0), false),
    UnaryOrError(.number(12.0), .number(1.0), false),
    UnaryOrError(.number(-29.0), .number(-1.0), false),
  ])
func signum(_ test: UnaryOrError) {
  expectResultOrError(
    test.want, fails: test.fails
  ) {
    try CtyFunction.signum(test.input)
  }
}

@Test(
  "TestParseInt",
  arguments: [
    BinaryOrError(.string("128"), .number(10), .number(128), false),
    BinaryOrError(.string("-128"), .number(10), .number(-128), false),
    BinaryOrError(.string("00128"), .number(10), .number(128), false),
    BinaryOrError(.string("-00128"), .number(10), .number(-128), false),
    BinaryOrError(.string("FF00"), .number(16), .number(65280), false),
    BinaryOrError(.string("ff00"), .number(16), .number(65280), false),
    BinaryOrError(.string("-FF00"), .number(16), .number(-65280), false),
    BinaryOrError(.string("00FF00"), .number(16), .number(65280), false),
    BinaryOrError(.string("-00FF00"), .number(16), .number(-65280), false),
    BinaryOrError(.string("1011111011101111"), .number(2), .number(48879), false),
    BinaryOrError(.string("aA"), .number(62), .number(656), false),
    BinaryOrError(.string("Aa"), .number(62), .number(2242), false),
    BinaryOrError(
      .string("999999999999999999999999999999999999999999999999999999999999"), .number(10),
      mustParseNumber("999999999999999999999999999999999999999999999999999999999999"), false),
    BinaryOrError(.string("FF"), .number(10), unknownNumber, true),
    BinaryOrError(.string("00FF"), .number(10), unknownNumber, true),
    BinaryOrError(.string("-00FF"), .number(10), unknownNumber, true),
    BinaryOrError(.number(2), .number(10), unknownNumber, true),
    BinaryOrError(.string("1"), .number(63), unknownNumber, true),
    BinaryOrError(.string("1"), .number(-1), unknownNumber, true),
    BinaryOrError(.string("1"), .number(1), unknownNumber, true),
    BinaryOrError(.string("1"), .number(0), unknownNumber, true),
    BinaryOrError(.string("1.2"), .number(10), unknownNumber, true),
  ])
func parseInt(_ test: BinaryOrError) {
  expectResultOrError(test.want, fails: test.fails) {
    try CtyFunction.parseInt(test.a, test.b)
  }
}
