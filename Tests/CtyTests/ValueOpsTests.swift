import Cty
import Foundation
import TestSupport
import Testing

private func mustParseNumber(_ text: String) -> CtyValue {
  // The tests parse only valid numbers.
  try! CtyValue.number(parsing: text)
}

/// The native type of capsuleTestType1. It is a class, so that a capsule
/// value has an identity.
private final class CapsuleTestType1Native: Sendable {
  let name: String

  init(_ name: String) {
    self.name = name
  }
}

/// The native type of capsuleTestType2.
private final class CapsuleTestType2Native: Sendable {
  let name: String

  init(_ name: String) {
    self.name = name
  }
}

private let capsuleTestType1 = CtyType.capsule("capsule test type 1", CapsuleTestType1Native.self)
private let capsuleTestType2 = CtyType.capsule("capsule test type 2", CapsuleTestType2Native.self)

/// A case with two operands and a result.
struct Binary: Sendable, CustomTestStringConvertible {
  let lhs: CtyValue
  let rhs: CtyValue
  let want: CtyValue

  init(_ lhs: CtyValue, _ rhs: CtyValue, _ want: CtyValue) {
    self.lhs = lhs
    self.rhs = rhs
    self.want = want
  }

  var testDescription: String { "\(lhs.debugDescription), \(rhs.debugDescription)" }
}

/// A case with two operands and a Swift result.
struct RawBinary: Sendable, CustomTestStringConvertible {
  let lhs: CtyValue
  let rhs: CtyValue
  let want: Bool

  init(_ lhs: CtyValue, _ rhs: CtyValue, _ want: Bool) {
    self.lhs = lhs
    self.rhs = rhs
    self.want = want
  }

  var testDescription: String { "\(lhs.debugDescription), \(rhs.debugDescription)" }
}

/// A case with one operand and a result.
struct Unary: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let want: CtyValue

  init(_ value: CtyValue, _ want: CtyValue) {
    self.value = value
    self.want = want
  }

  var testDescription: String { value.debugDescription }
}

struct GetAttrCase: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let name: String
  let want: CtyValue

  init(_ value: CtyValue, _ name: String, _ want: CtyValue) {
    self.value = value
    self.name = name
    self.want = want
  }

  var testDescription: String { "\(value.debugDescription), \(name)" }
}

struct WhollyCase: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let want: Bool

  init(_ value: CtyValue, _ want: Bool) {
    self.value = value
    self.want = want
  }

  var testDescription: String { value.debugDescription }
}

struct ElementsCase: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let want: [(key: CtyValue, value: CtyValue)]

  init(_ value: CtyValue, _ want: [(CtyValue, CtyValue)]) {
    self.value = value
    self.want = want.map { (key: $0.0, value: $0.1) }
  }

  var testDescription: String { value.debugDescription }
}

struct ForEachCase: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let want: [(key: CtyValue, value: CtyValue)]
  let stopped: Bool

  init(_ value: CtyValue, _ want: [(CtyValue, CtyValue)], _ stopped: Bool) {
    self.value = value
    self.want = want.map { (key: $0.0, value: $0.1) }
    self.stopped = stopped
  }

  var testDescription: String { value.debugDescription }
}

/// The ID of a call, as `%#v` prints the values.
private func callSyntax(_ receiver: CtyValue, _ method: String, _ args: CtyValue...) -> String {
  "\(receiver.debugDescription).\(method)(\(args.map(\.debugDescription).joined(separator: ", ")))"
}

@Suite struct ValueOpsTests {
  static let capsuleA = CtyValue.capsule(capsuleTestType1, CapsuleTestType1Native("capsuleA"))
  static let capsuleB = CtyValue.capsule(capsuleTestType1, CapsuleTestType1Native("capsuleB"))
  static let capsuleC = CtyValue.capsule(capsuleTestType2, CapsuleTestType2Native("capsuleC"))
  static let unknownResult = CtyValue.unknown(.bool).refinedAsNotNull()

  static let equalsCases: [Binary] = try! [
    // Booleans
    Binary(
      .bool(true),
      .bool(true),
      .bool(true)
    ),
    Binary(
      .bool(false),
      .bool(false),
      .bool(true)
    ),
    Binary(
      .bool(true),
      .bool(false),
      .bool(false)
    ),

    // Numbers
    Binary(
      .number(1),
      .number(2),
      .bool(false)
    ),
    Binary(
      .number(2),
      .number(2),
      .bool(true)
    ),
    Binary(
      .number(2),
      .number(2.2),
      .bool(false)
    ),
    Binary(
      .number(2.0),
      .number(2.2),
      .bool(false)
    ),
    Binary(
      mustParseNumber("0.0"),
      mustParseNumber("-0.0"),  // a statically-generated negative zero
      .bool(true)
    ),
    Binary(
      .number(0.0),
      try! .number(0.0).multiplied(by: .number(-1)),  // a dynamically-generated negative zero
      .bool(true)
    ),
    Binary(
      mustParseNumber("3.14159265358979323846264338327950288419716939937510582097494459"),
      mustParseNumber("3.14159265358979323846264338327950288419716939937510582097494459"),
      .bool(true)
    ),
    Binary(
      mustParseNumber("-3.14159265358979323846264338327950288419716939937510582097494459"),
      mustParseNumber("-3.14159265358979323846264338327950288419716939937510582097494459"),
      .bool(true)
    ),
    Binary(
      mustParseNumber("3.14159265358979323846264338327950288419716939937510582097494459"),
      mustParseNumber("-3.14159265358979323846264338327950288419716939937510582097494459"),
      .bool(false)
    ),
    Binary(
      mustParseNumber("1.2"),
      .number(1.2),
      .bool(true)
    ),
    Binary(
      mustParseNumber("1.22222"),
      .number(1.22222),
      .bool(true)
    ),
    Binary(
      mustParseNumber("9223372036854775808"),
      .number(Double(9_223_372_036_854_775_808.0)),
      .bool(true)
    ),

    // Strings
    Binary(
      .string(""),
      .string(""),
      .bool(true)
    ),
    Binary(
      .string("hello"),
      .string("hello"),
      .bool(true)
    ),
    Binary(
      .string("hello"),
      .string("world"),
      .bool(false)
    ),
    Binary(
      .string("0"),
      .string(""),
      .bool(false)
    ),
    Binary(
      .string("años"),
      .string("años"),
      .bool(true)
    ),
    Binary(
      // Combining marks are normalized by StringVal
      .string("años"),  // (precomposed tilde-n)
      .string("años"),  // (combining tilde followed by bare n)
      .bool(true)
    ),
    Binary(
      // tilde-n does not normalize with bare n
      .string("años"),
      .string("anos"),
      .bool(false)
    ),

    // Objects
    Binary(
      .object([:]),
      .object([:]),
      .bool(true)
    ),
    Binary(
      .object([
        "num": .number(1)
      ]),
      .object([
        "num": .number(1)
      ]),
      .bool(true)
    ),
    Binary(
      .object([
        "h\u{00e9}llo": .number(1)  // precombined é
      ]),
      .object([
        "he\u{0301}llo": .number(1)  // e with combining acute accent
      ]),
      .bool(true)
    ),
    Binary(
      .object([
        "num": .number(1)
      ]),
      .object([:]),
      .bool(false)
    ),
    Binary(
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .bool(true)
    ),
    Binary(
      .object([
        "num": .number(1)
      ]),
      .object([
        "num": .number(2)
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "num": .number(1)
      ]),
      .object([
        "othernum": .number(1)
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .object([
        "num": .number(1)
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .object([
        "num": .number(1),
        "flag": .bool(false),
      ]),
      .bool(false)
    ),

    // Tuples
    Binary(
      .emptyTuple,
      .emptyTuple,
      .bool(true)
    ),
    Binary(
      .tuple([.number(1)]),
      .tuple([.number(1)]),
      .bool(true)
    ),
    Binary(
      .tuple([.number(1)]),
      .tuple([.number(2)]),
      .bool(false)
    ),
    Binary(
      .tuple([.string("hi")]),
      .tuple([.number(1)]),
      .bool(false)
    ),
    Binary(
      .tuple([.number(1)]),
      .tuple([.number(1), .number(2)]),
      .bool(false)
    ),
    Binary(
      .tuple([.number(1), .number(2)]),
      .tuple([.number(1)]),
      .bool(false)
    ),
    Binary(
      .tuple([.number(1), .number(2)]),
      .tuple([.number(1), .number(2)]),
      .bool(true)
    ),
    Binary(
      .tuple([.unknown(.number)]),
      .tuple([.number(1)]),
      unknownResult
    ),
    Binary(
      .tuple([.unknown(.number)]),
      .tuple([.unknown(.number)]),
      unknownResult
    ),
    Binary(
      .tuple([.number(1)]),
      .tuple([.unknown(.number)]),
      unknownResult
    ),
    Binary(
      .tuple([.number(1)]),
      .tuple([.dynamic]),
      unknownResult
    ),
    Binary(
      .tuple([.dynamic]),
      .tuple([.number(1)]),
      unknownResult
    ),
    Binary(
      .tuple([.number(1)]),
      .unknown(.tuple([.number])),
      unknownResult
    ),
    Binary(
      .unknown(.tuple([.number])),
      .tuple([.number(1)]),
      unknownResult
    ),
    Binary(
      .dynamic,
      .tuple([.number(1)]),
      unknownResult
    ),
    Binary(
      .tuple([.number(1)]),
      .dynamic,
      unknownResult
    ),

    // Lists
    Binary(
      .emptyList(of: .number),
      .emptyList(of: .number),
      .bool(true)
    ),
    Binary(
      .emptyList(of: .number),
      .emptyList(of: .bool),
      .bool(false)
    ),
    Binary(
      .list([
        .number(1)
      ]),
      .list([
        .number(1)
      ]),
      .bool(true)
    ),
    Binary(
      .list([
        .number(1)
      ]),
      .emptyList(of: .string),
      .bool(false)
    ),
    Binary(
      .list([
        .number(1),
        .number(2),
      ]),
      .list([
        .number(1),
        .number(2),
      ]),
      .bool(true)
    ),
    Binary(
      .list([
        .number(1)
      ]),
      .list([
        .number(2)
      ]),
      .bool(false)
    ),
    Binary(
      .list([
        .number(1),
        .number(2),
      ]),
      .list([
        .number(1)
      ]),
      .bool(false)
    ),
    Binary(
      .list([
        .number(1)
      ]),
      .list([
        .number(1),
        .number(2),
      ]),
      .bool(false)
    ),

    // Maps
    Binary(
      .emptyMap(of: .number),
      .emptyMap(of: .number),
      .bool(true)
    ),
    Binary(
      .emptyMap(of: .number),
      .emptyMap(of: .bool),
      .bool(false)
    ),
    Binary(
      .map([
        "num": .number(1)
      ]),
      .map([
        "num": .number(1)
      ]),
      .bool(true)
    ),
    Binary(
      .map([
        "h\u{00e9}llo": .number(1)  // precombined é
      ]),
      .map([
        "he\u{0301}llo": .number(1)  // e with combining acute accent
      ]),
      .bool(true)
    ),
    Binary(
      .map([
        "num": .number(1)
      ]),
      .emptyMap(of: .string),
      .bool(false)
    ),
    Binary(
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .bool(true)
    ),
    Binary(
      .map([
        "num": .number(1)
      ]),
      .map([
        "num": .number(2)
      ]),
      .bool(false)
    ),
    Binary(
      .map([
        "num": .number(1)
      ]),
      .map([
        "othernum": .number(1)
      ]),
      .bool(false)
    ),
    Binary(
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .map([
        "num1": .number(1)
      ]),
      .bool(false)
    ),
    Binary(
      .map([
        "num1": .number(1)
      ]),
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .bool(false)
    ),
    Binary(
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .map([
        "num1": .number(1),
        "num2": .number(3),
      ]),
      .bool(false)
    ),

    // Sets
    Binary(
      .emptySet(of: .number),
      .emptySet(of: .number),
      .bool(true)
    ),
    Binary(
      .emptySet(of: .number),
      .emptySet(of: .bool),
      .bool(false)
    ),
    Binary(
      .set([
        .number(1)
      ]),
      .set([
        .number(1)
      ]),
      .bool(true)
    ),
    Binary(
      .set([
        .number(1)
      ]),
      .emptySet(of: .string),
      .bool(false)
    ),
    Binary(
      .set([
        .number(1),
        .number(2),
      ]),
      .set([
        .number(2),
        .number(1),
      ]),
      .bool(true)
    ),
    Binary(
      .set([
        .number(1)
      ]),
      .set([
        .number(2)
      ]),
      .bool(false)
    ),
    Binary(
      .set([
        .number(1),
        .number(2),
      ]),
      .set([
        .number(1)
      ]),
      .bool(false)
    ),
    Binary(
      .set([
        .number(1)
      ]),
      .set([
        .number(1),
        .number(2),
      ]),
      .bool(false)
    ),
    Binary(
      .set([
        .number(1)
      ]),
      .set([
        .unknown(.number)
      ]),
      unknownResult
    ),
    Binary(
      .set([
        .number(1)
      ]),
      .set([
        .number(1),
        .unknown(.number),
      ]),
      unknownResult
    ),
    Binary(
      .set([
        .number(1),
        .unknown(.number),
      ]),
      .set([
        .number(1)
      ]),
      unknownResult
    ),

    // Capsules
    Binary(
      capsuleA,
      capsuleA,
      .true
    ),
    Binary(
      capsuleA,
      capsuleB,
      .false
    ),
    Binary(
      capsuleA,
      capsuleC,
      .false
    ),
    Binary(
      capsuleA,
      .unknown(capsuleTestType1),  // same type
      unknownResult
    ),
    Binary(
      capsuleA,
      .unknown(capsuleTestType2),  // different type
      .false
    ),

    // Unknowns and Dynamics
    Binary(
      .number(2),
      .unknown(.number),
      unknownResult
    ),
    Binary(
      .number(1),
      .dynamic,
      unknownResult
    ),
    Binary(
      .number(2),
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.zero)) },
      unknownResult
    ),
    Binary(
      .number(2),
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(4))) },
      .false  // deduction from refinement
    ),
    Binary(
      .dynamic,
      .bool(true),
      unknownResult
    ),
    Binary(
      .dynamic,
      .dynamic,
      unknownResult
    ),
    Binary(
      .list([
        .string("hi"),
        .dynamic,
      ]),
      .list([
        .string("hi"),
        .dynamic,
      ]),
      unknownResult
    ),
    Binary(
      .list([
        .string("hi"),
        .unknown(.string),
      ]),
      .list([
        .string("hi"),
        .unknown(.string),
      ]),
      unknownResult
    ),
    Binary(
      .unknown(.list(.string)).refined { $0.limitLength(to: 1...) },
      .emptyList(of: .string),
      .false  // deduction from refinement
    ),
    Binary(
      .map([
        "static": .string("hi"),
        "dynamic": .dynamic,
      ]),
      .map([
        "static": .string("hi"),
        "dynamic": .dynamic,
      ]),
      unknownResult
    ),
    Binary(
      .map([
        "static": .string("hi"),
        "dynamic": .unknown(.string),
      ]),
      .map([
        "static": .string("hi"),
        "dynamic": .unknown(.string),
      ]),
      unknownResult
    ),
    Binary(
      .null(.string),
      .null(.dynamic),
      .true
    ),
    Binary(
      .null(.string),
      .null(.string),
      .true
    ),
    Binary(
      .unknown(.string),
      .unknown(.number),
      unknownResult
    ),
    Binary(
      .string(""),
      .null(.dynamic),
      .false
    ),
    Binary(
      .string(""),
      .null(.string),
      .false
    ),
    Binary(
      .string(""),
      .unknown(.string),
      unknownResult
    ),
    Binary(
      .null(.dynamic),
      .null(.dynamic),
      .true
    ),
    Binary(
      .null(.string),
      .unknown(.number),
      unknownResult  // because second operand might eventually be null
    ),
    Binary(
      .unknown(.string),
      .null(.number),
      unknownResult  // because first operand might eventually be null
    ),
    Binary(
      .unknown(.string),
      .unknown(.number),
      unknownResult  // because both operands might eventually be null
    ),
    Binary(
      .string("hello"),
      .unknown(.number),
      .false  // because no number value -- even null -- can be equal to a non-null string
    ),
    Binary(
      .unknown(.string),
      .number(1),
      .false  // because no string value -- even null -- can be equal to a non-null number
    ),
    Binary(
      .object([
        "a": .string("a")
      ]),
      // A null value is always known
      .object([
        "a": .null(.dynamic)
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "a": .null(.dynamic)
      ]),
      .object([
        "a": .null(.dynamic)
      ]),
      .bool(true)
    ),
    Binary(
      .object([
        "a": .string("a"),
        "b": .unknown(.number),
      ]),
      // While we have a dynamic type, the different object types should
      // still compare false
      .object([
        "a": .null(.dynamic),
        "c": .unknown(.number),
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "a": .string("a"),
        "b": .unknown(.number),
      ]),
      // While we have a dynamic type, the different object types should
      // still compare false
      .object([
        "a": .dynamic,
        "c": .unknown(.number),
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "a": .null(.dynamic)
      ]),
      .object([
        "a": .dynamic
      ]),
      unknownResult
    ),
    Binary(
      .object([
        "a": .null(.list(.string))
      ]),
      // While the unknown val does contain dynamic types, the overall
      // container types can't conform.
      .object([
        "a": .unknown(.list(.list(.dynamic)))
      ]),
      .bool(false)
    ),
    Binary(
      .object([
        "a": .null(.list(.list(.string)))
      ]),
      .object([
        "a": .unknown(.list(.list(.dynamic)))
      ]),
      unknownResult
    ),
    Binary(
      .null(.string),
      .unknown(.string).refinedAsNotNull(),
      .false
    ),
    Binary(
      .unknown(.string).refinedAsNotNull(),
      .null(.string),
      .false
    ),
    Binary(
      .unknown(.string).refined { $0.requireNull() },
      .null(.string),
      .true  // The refinement collapses to .null(.string)
    ),
    Binary(
      .null(.string),
      .unknown(.string).refined { $0.requireNull() },
      .true  // The refinement collapses to .null(.string)
    ),
    Binary(
      .unknown(.string).refined { $0.requirePrefix("foo-") },
      .string("notfoo-bar"),
      .false  // Deduction from refinement
    ),
    Binary(
      .string(""),
      .unknown(.string).refined { $0.requirePrefix("foo-") },
      .false  // Deduction from refinement
    ),
    Binary(
      .string("").marked("a"),
      .unknown(.string).marked("b").refined { $0.requirePrefix("foo-") },
      .false.marked("a").marked("b")  // Deduction from refinement
    ),
    Binary(
      .unknown(.string).refined { $0.requirePrefix("foo-") },
      .string("foo-bar"),
      unknownResult
    ),

    // Marks
    Binary(
      .string("a").marked(1),
      .string("b"),
      .false.marked(1)
    ),
    Binary(
      .string("a"),
      .string("b").marked(2),
      .false.marked(2)
    ),
    Binary(
      .string("a").marked(1),
      .string("b").marked(2),
      .false.withMarks(CtyValueMarks(1, 2))
    ),
    Binary(
      .map([
        "a": .string("a").marked("boop")
      ]),
      .map([
        "a": .string("a").marked("blop")
      ]),
      .true.withMarks(CtyValueMarks("boop", "blop"))
    ),
    Binary(
      .object([
        "a": .string("a").marked("nested")
      ]).marked("toplevel a"),
      .null(
        .object([
          "a": .string
        ])
      ).marked("toplevel b"),
      .false.withMarks(CtyValueMarks("toplevel a", "toplevel b"))
    ),
    Binary(
      .null(
        .object([
          "a": .string
        ])
      ).marked("toplevel a"),
      .null(
        .object([
          "a": .string
        ])
      ).marked("toplevel b"),
      .true.withMarks(CtyValueMarks("toplevel a", "toplevel b"))
    ),
  ]

  static let rawEqualsCases: [RawBinary] = try! [
    // Booleans
    RawBinary(
      .bool(true),
      .bool(true),
      true
    ),
    RawBinary(
      .bool(false),
      .bool(false),
      true
    ),
    RawBinary(
      .bool(true),
      .bool(false),
      false
    ),

    // Numbers
    RawBinary(
      .number(1),
      .number(2),
      false
    ),
    RawBinary(
      .number(2),
      .number(2),
      true
    ),

    // Strings
    RawBinary(
      .string(""),
      .string(""),
      true
    ),
    RawBinary(
      .string("hello"),
      .string("hello"),
      true
    ),
    RawBinary(
      .string("hello"),
      .string("world"),
      false
    ),
    RawBinary(
      .string("0"),
      .string(""),
      false
    ),
    RawBinary(
      .string("años"),
      .string("años"),
      true
    ),
    RawBinary(
      // Combining marks are normalized by StringVal
      .string("años"),  // (precomposed tilde-n)
      .string("años"),  // (combining tilde followed by bare n)
      true
    ),
    RawBinary(
      // tilde-n does not normalize with bare n
      .string("años"),
      .string("anos"),
      false
    ),

    // Objects
    RawBinary(
      .object([:]),
      .object([:]),
      true
    ),
    RawBinary(
      .object([
        "num": .number(1)
      ]),
      .object([
        "num": .number(1)
      ]),
      true
    ),
    RawBinary(
      .object([
        "h\u{00e9}llo": .number(1)  // precombined é
      ]),
      .object([
        "he\u{0301}llo": .number(1)  // e with combining acute accent
      ]),
      true
    ),
    RawBinary(
      .object([
        "num": .number(1)
      ]),
      .object([:]),
      false
    ),
    RawBinary(
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      true
    ),
    RawBinary(
      .object([
        "num": .number(1)
      ]),
      .object([
        "num": .number(2)
      ]),
      false
    ),
    RawBinary(
      .object([
        "num": .number(1)
      ]),
      .object([
        "othernum": .number(1)
      ]),
      false
    ),
    RawBinary(
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .object([
        "num": .number(1)
      ]),
      false
    ),
    RawBinary(
      .object([
        "num": .number(1),
        "flag": .bool(true),
      ]),
      .object([
        "num": .number(1),
        "flag": .bool(false),
      ]),
      false
    ),

    // Tuples
    RawBinary(
      .emptyTuple,
      .emptyTuple,
      true
    ),
    RawBinary(
      .tuple([.number(1)]),
      .tuple([.number(1)]),
      true
    ),
    RawBinary(
      .tuple([.number(1)]),
      .tuple([.number(2)]),
      false
    ),
    RawBinary(
      .tuple([.string("hi")]),
      .tuple([.number(1)]),
      false
    ),
    RawBinary(
      .tuple([.number(1)]),
      .tuple([.number(1), .number(2)]),
      false
    ),
    RawBinary(
      .tuple([.number(1), .number(2)]),
      .tuple([.number(1)]),
      false
    ),
    RawBinary(
      .tuple([.number(1), .number(2)]),
      .tuple([.number(1), .number(2)]),
      true
    ),
    RawBinary(
      .tuple([.unknown(.number)]),
      .tuple([.number(1)]),
      false
    ),
    RawBinary(
      .tuple([.unknown(.number)]),
      .tuple([.unknown(.number)]),
      true
    ),
    RawBinary(
      .tuple([.number(1)]),
      .tuple([.unknown(.number)]),
      false
    ),
    RawBinary(
      .tuple([.number(1)]),
      .tuple([.dynamic]),
      false
    ),
    RawBinary(
      .tuple([.dynamic]),
      .tuple([.number(1)]),
      false
    ),
    RawBinary(
      .tuple([.number(1)]),
      .unknown(.tuple([.number])),
      false
    ),
    RawBinary(
      .unknown(.tuple([.number])),
      .tuple([.number(1)]),
      false
    ),
    RawBinary(
      .dynamic,
      .tuple([.number(1)]),
      false
    ),
    RawBinary(
      .tuple([.number(1)]),
      .dynamic,
      false
    ),

    // Lists
    RawBinary(
      .emptyList(of: .number),
      .emptyList(of: .number),
      true
    ),
    RawBinary(
      .emptyList(of: .number),
      .emptyList(of: .bool),
      false
    ),
    RawBinary(
      .list([
        .number(1)
      ]),
      .list([
        .number(1)
      ]),
      true
    ),
    RawBinary(
      .list([
        .number(1)
      ]),
      .emptyList(of: .string),
      false
    ),
    RawBinary(
      .list([
        .number(1),
        .number(2),
      ]),
      .list([
        .number(1),
        .number(2),
      ]),
      true
    ),
    RawBinary(
      .list([
        .number(1)
      ]),
      .list([
        .number(2)
      ]),
      false
    ),
    RawBinary(
      .list([
        .number(1),
        .number(2),
      ]),
      .list([
        .number(1)
      ]),
      false
    ),
    RawBinary(
      .list([
        .number(1)
      ]),
      .list([
        .number(1),
        .number(2),
      ]),
      false
    ),

    // Maps
    RawBinary(
      .emptyMap(of: .number),
      .emptyMap(of: .number),
      true
    ),
    RawBinary(
      .emptyMap(of: .number).marked("a"),
      .emptyMap(of: .number).marked("a"),
      true
    ),
    RawBinary(
      .emptyMap(of: .number).marked("a"),
      .emptyMap(of: .number),
      false
    ),
    RawBinary(
      .emptyMap(of: .number),
      .emptyMap(of: .number).marked("a"),
      false
    ),
    RawBinary(
      .emptyMap(of: .number).marked("a"),
      .emptyMap(of: .number).marked("a").marked("b"),
      false
    ),
    RawBinary(
      .emptyMap(of: .number),
      .emptyMap(of: .bool),
      false
    ),
    RawBinary(
      .map([
        "num": .number(1)
      ]),
      .map([
        "num": .number(1)
      ]),
      true
    ),
    RawBinary(
      .map([
        "h\u{00e9}llo": .number(1)  // precombined é
      ]),
      .map([
        "he\u{0301}llo": .number(1)  // e with combining acute accent
      ]),
      true
    ),
    RawBinary(
      .map([
        "num": .number(1)
      ]),
      .emptyMap(of: .string),
      false
    ),
    RawBinary(
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      true
    ),
    RawBinary(
      .map([
        "num": .number(1)
      ]),
      .map([
        "num": .number(2)
      ]),
      false
    ),
    RawBinary(
      .map([
        "num": .number(1)
      ]),
      .map([
        "othernum": .number(1)
      ]),
      false
    ),
    RawBinary(
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .map([
        "num1": .number(1)
      ]),
      false
    ),
    RawBinary(
      .map([
        "num1": .number(1)
      ]),
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      false
    ),
    RawBinary(
      .map([
        "num1": .number(1),
        "num2": .number(2),
      ]),
      .map([
        "num1": .number(1),
        "num2": .number(3),
      ]),
      false
    ),

    // Sets
    RawBinary(
      .emptySet(of: .number),
      .emptySet(of: .number),
      true
    ),
    RawBinary(
      .emptySet(of: .number),
      .emptySet(of: .bool),
      false
    ),
    RawBinary(
      .set([
        .number(1)
      ]),
      .set([
        .number(1)
      ]),
      true
    ),
    RawBinary(
      .set([
        .number(1)
      ]),
      .emptySet(of: .string),
      false
    ),
    RawBinary(
      .set([
        .number(1),
        .number(2),
      ]),
      .set([
        .number(2),
        .number(1),
      ]),
      true
    ),
    RawBinary(
      .set([
        .number(1)
      ]),
      .set([
        .number(2)
      ]),
      false
    ),
    RawBinary(
      .set([
        .number(1),
        .number(2),
      ]),
      .set([
        .number(1)
      ]),
      false
    ),
    RawBinary(
      .set([
        .number(1)
      ]),
      .set([
        .number(1),
        .number(2),
      ]),
      false
    ),

    // Capsules
    RawBinary(
      capsuleA,
      capsuleA,
      true
    ),
    RawBinary(
      capsuleA,
      capsuleB,
      false
    ),
    RawBinary(
      capsuleA,
      capsuleC,
      false
    ),
    RawBinary(
      capsuleA,
      .unknown(capsuleTestType1),  // same type
      false
    ),
    RawBinary(
      capsuleA,
      .unknown(capsuleTestType2),  // different type
      false
    ),

    // Unknowns and Dynamics
    RawBinary(
      .number(2),
      .unknown(.number),
      false
    ),
    RawBinary(
      .number(1),
      .dynamic,
      false
    ),
    RawBinary(
      .dynamic,
      .bool(true),
      false
    ),
    RawBinary(
      .dynamic,
      .dynamic,
      true
    ),
    RawBinary(
      .list([
        .string("hi"),
        .dynamic,
      ]),
      .list([
        .string("hi"),
        .dynamic,
      ]),
      true
    ),
    RawBinary(
      .list([
        .string("hi"),
        .unknown(.string),
      ]),
      .list([
        .string("hi"),
        .unknown(.string),
      ]),
      true
    ),
    RawBinary(
      .map([
        "static": .string("hi"),
        "dynamic": .dynamic,
      ]),
      .map([
        "static": .string("hi"),
        "dynamic": .dynamic,
      ]),
      true
    ),
    RawBinary(
      .map([
        "static": .string("hi"),
        "dynamic": .unknown(.string),
      ]),
      .map([
        "static": .string("hi"),
        "dynamic": .unknown(.string),
      ]),
      true
    ),

    RawBinary(
      .null(.string),
      .null(.dynamic),
      false
    ),
    RawBinary(
      .null(.string),
      .null(.string),
      true
    ),
    RawBinary(
      .unknown(.string),
      .unknown(.number),
      false
    ),
    RawBinary(
      .string(""),
      .null(.dynamic),
      false
    ),
    RawBinary(
      .string(""),
      .null(.string),
      false
    ),
    RawBinary(
      .string(""),
      .unknown(.string),
      false
    ),
    RawBinary(
      .null(.dynamic),
      .null(.dynamic),
      true
    ),
    RawBinary(
      .null(.string),
      .unknown(.number),
      false  // because second operand might eventually be null
    ),
    RawBinary(
      .unknown(.string),
      .null(.number),
      false  // because first operand might eventually be null
    ),
    RawBinary(
      .unknown(.string),
      .unknown(.number),
      false  // because both operands might eventually be null
    ),
    RawBinary(
      .string("hello"),
      .unknown(.number),
      false  // because no number value -- even null -- can be equal to a non-null string
    ),
    RawBinary(
      .unknown(.string),
      .number(1),
      false  // because no string value -- even null -- can be equal to a non-null number
    ),
    RawBinary(
      .object([
        "a": .string("a")
      ]),
      // A null value is always known
      .object([
        "a": .null(.dynamic)
      ]),
      false
    ),
    RawBinary(
      .object([
        "a": .null(.dynamic)
      ]),
      .object([
        "a": .null(.dynamic)
      ]),
      true
    ),
    RawBinary(
      .object([
        "a": .string("a"),
        "b": .unknown(.number),
      ]),
      // While we have a dynamic type, the different object types should
      // still compare false
      .object([
        "a": .null(.dynamic),
        "c": .unknown(.number),
      ]),
      false
    ),
    RawBinary(
      .object([
        "a": .string("a"),
        "b": .unknown(.number),
      ]),
      // While we have a dynamic type, the different object types should
      // still compare false
      .object([
        "a": .dynamic,
        "c": .unknown(.number),
      ]),
      false
    ),
    RawBinary(
      .object([
        "a": .null(.dynamic)
      ]),
      .object([
        "a": .dynamic
      ]),
      false
    ),
    RawBinary(
      .object([
        "a": .null(.list(.string))
      ]),
      // While the unknown val does contain dynamic types, the overall
      // container types can't conform.
      .object([
        "a": .unknown(.list(.list(.dynamic)))
      ]),
      false
    ),
    RawBinary(
      .object([
        "a": .null(.list(.list(.string)))
      ]),
      .object([
        "a": .unknown(.list(.list(.dynamic)))
      ]),
      false
    ),
    RawBinary(
      .object([
        "a": .set([
          .object([
            "b": .unknown(.string)
          ])
        ])
      ]),
      .object([
        "a": .set([
          .object([
            "b": .unknown(.string)
          ])
        ])
      ]),
      true
    ),
    RawBinary(
      .object([
        "a": .set([
          .object([
            "b": .unknown(.string),
            "c": .string("cee"),
          ])
        ])
      ]),
      .object([
        "a": .set([
          .object([
            "b": .unknown(.string),
            "c": .string("cee"),
          ])
        ])
      ]),
      true
    ),
    RawBinary(
      .object([
        "a": .set([
          .object([
            "b": .unknown(.string)
          ])
        ])
      ]),
      .object([
        "a": .set([
          .object([
            "c": .unknown(.string)
          ])
        ])
      ]),
      false
    ),
    RawBinary(
      .unknown(.bool).refinedAsNotNull(),
      .unknown(.bool),
      false
    ),
    RawBinary(
      .unknown(.bool),
      .unknown(.bool).refinedAsNotNull(),
      false
    ),
    RawBinary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
      },
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(2)))
      },
      false
    ),
    RawBinary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
      },
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
      },
      true
    ),
    RawBinary(
      .unknown(.string),
      .unknown(.string).refined { $0.requirePrefix("foo") },
      false
    ),
    RawBinary(
      .unknown(.string).refined { $0.requirePrefix("foo") },
      .unknown(.string).refined { $0.requirePrefix("foo") },
      true
    ),
    RawBinary(
      .unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix("foo")
      },
      .unknown(.string).refined { $0.requirePrefix("foo") },
      false
    ),
    RawBinary(
      .unknown(.string).refined { $0.requirePrefix("foo") },
      .unknown(.string).refined { $0.requirePrefix("bar") },
      false
    ),
    RawBinary(
      .unknown(.string).refined { $0.requireNull() },
      .null(.string),
      true  // The refinement expression collapses into a simple null
    ),
    RawBinary(
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.zero)) },
      .zero,
      false  // Refinement can't collapse to zero because it might be null
    ),
    RawBinary(
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.zero))
      },
      .zero,
      true  // Refinement collapses to zero because it's not null and the two bounds are equal
    ),
    RawBinary(
      .unknown(.list(.string)).refined {
        $0.excludeNull()
        $0.limitLength(to: ...0)
      },
      .emptyList(of: .string),
      // The lower bound of a collection length is at least zero, so this
      // refinement collapses to an empty list.
      true
    ),

    // Marks
    RawBinary(
      .string("a").marked(1),
      .string("b"),
      false
    ),
    RawBinary(
      .string("a"),
      .string("b").marked(2),
      false
    ),
    RawBinary(
      .string("a").marked(1),
      .string("b").marked(2),
      false
    ),
  ]

  static let addCases: [Binary] = [
    Binary(
      .number(1),
      .number(2),
      .number(3)
    ),
    Binary(
      .number(1),
      .number(-2),
      .number(-1)
    ),
    Binary(
      .number(1),
      .number(0.5),
      .number(1.5)
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(3)))
      }
    ),
    Binary(
      .zero,
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(2)))
      }
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(4)))
      }
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(1)))
        $0.limitNumber(to: .exclusive(.number(2)))
      },
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(3)))
      }
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(1)))
        $0.limitNumber(to: .exclusive(.number(2)))
      },
      .unknown(.number).refined {
        $0.limitNumber(from: .exclusive(.number(2)))
        $0.limitNumber(to: .exclusive(.number(3)))
      },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(3)))
        $0.limitNumber(to: .inclusive(.number(5)))
      }
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .zero.marked(1),
      .zero,
      .zero.marked(1)
    ),
    Binary(
      .zero,
      .zero.marked(2),
      .zero.marked(2)
    ),
    Binary(
      .zero.marked(1),
      .zero.marked(2),
      .zero.withMarks(CtyValueMarks(1, 2))
    ),

  ]

  static let subtractCases: [Binary] = [
    Binary(
      .number(1),
      .number(2),
      .number(-1)
    ),
    Binary(
      .number(1),
      .number(-2),
      .number(3)
    ),
    Binary(
      .number(1),
      .number(0.5),
      .number(0.5)
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(to: .inclusive(.number(-1)))
      }
    ),
    Binary(
      .zero,
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(to: .inclusive(.number(-2)))
      }
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .unknown(.number).refinedAsNotNull()  // The result has no range refinement
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(1)))
        $0.limitNumber(to: .exclusive(.number(2)))
      },
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(to: .inclusive(.number(0)))
      }
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(1)))
        $0.limitNumber(to: .exclusive(.number(2)))
      },
      .unknown(.number).refined {
        $0.limitNumber(from: .exclusive(.number(2)))
        $0.limitNumber(to: .exclusive(.number(3)))
      },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(-2)))
        $0.limitNumber(to: .inclusive(.number(0)))
      }
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .zero.marked(1),
      .zero,
      .zero.marked(1)
    ),
    Binary(
      .zero,
      .zero.marked(2),
      .zero.marked(2)
    ),
    Binary(
      .zero.marked(1),
      .zero.marked(2),
      .zero.withMarks(CtyValueMarks(1, 2))
    ),

  ]

  static let negateCases: [Unary] = [
    Unary(
      .number(1),
      .number(-1)
    ),
    Unary(
      .number(0.5),
      .number(-0.5)
    ),
    Unary(
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Unary(
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Unary(
      .zero.marked(1),
      .zero.marked(1)
    ),

  ]

  static let multiplyCases: [Binary] = [
    Binary(
      .number(4),
      .number(2),
      .number(8)
    ),
    Binary(
      .number(1),
      .number(-2),
      .number(-2)
    ),
    Binary(
      .number(5),
      .number(0.5),
      .number(2.5)
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(3),
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(6)))
      }
    ),
    Binary(
      .zero,
      .unknown(.number),
      .zero
    ),
    Binary(
      .unknown(.number),
      .zero,
      .zero
    ),
    Binary(
      .zero,
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .zero
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(4))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(8)))
      }
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(3)))
        $0.limitNumber(to: .exclusive(.number(4)))
      },
      .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(2))) },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(6)))
      }
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(1)))
        $0.limitNumber(to: .exclusive(.number(2)))
      },
      .unknown(.number).refined {
        $0.limitNumber(from: .exclusive(.number(2)))
        $0.limitNumber(to: .exclusive(.number(3)))
      },
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(2)))
        $0.limitNumber(to: .inclusive(.number(6)))
      }
    ),
    Binary(
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.number(1)))
        $0.limitNumber(to: .exclusive(.number(2)))
      },
      .zero,
      .zero  // deduced by refinement
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .zero.marked(1),
      .zero,
      .zero.marked(1)
    ),
    Binary(
      .zero,
      .zero.marked(2),
      .zero.marked(2)
    ),
    Binary(
      .zero.marked(1),
      .zero.marked(2),
      .zero.withMarks(CtyValueMarks(1, 2))
    ),
    Binary(
      mustParseNumber("967323432120515089486873574508975134568969931547"),
      .number(Double(12345)),
      mustParseNumber("11941607769527758779715454277313298036253933804947715")
    ),
    Binary(
      .number(22337203685475.5),
      .number(22337203685475.5),
      mustParseNumber("498950668486420259929661100.2")
    ),

  ]

  static let divideCases: [Binary] = [
    Binary(
      .number(10),
      .number(2),
      .number(5)
    ),
    Binary(
      .number(1),
      .number(-2),
      .number(-0.5)
    ),
    Binary(
      .number(5),
      .number(0.5),
      .number(10)
    ),
    Binary(
      .number(5),
      .number(0),
      .positiveInfinity
    ),
    Binary(
      .number(-5),
      .number(0),
      .negativeInfinity
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .zero.marked(1),
      .number(1),
      .zero.marked(1)
    ),
    Binary(
      .zero,
      .number(1).marked(2),
      .zero.marked(2)
    ),
    Binary(
      .zero.marked(1),
      .number(1).marked(2),
      .zero.withMarks(CtyValueMarks(1, 2))
    ),

  ]

  static let moduloCases: [Binary] = [
    Binary(
      .number(10),
      .number(2),
      .number(0)
    ),
    Binary(
      .number(-10),
      .number(2),
      .number(0)
    ),
    Binary(
      .number(11),
      .number(2),
      .number(1)
    ),
    Binary(
      .number(-11),
      .number(2),
      .number(-1)
    ),
    Binary(
      .number(1),
      .number(-2),
      .number(Double(1))
    ),
    Binary(
      .number(5),
      .number(0.5),
      .number(0)
    ),
    Binary(
      .number(5),
      .number(1.5),
      .number(0.5)
    ),
    Binary(
      .number(5),
      .number(0),
      .number(5)
    ),
    Binary(
      .number(-5),
      .number(0),
      .number(-5)
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.number).refinedAsNotNull()
    ),
    Binary(
      .number(10).marked(1),
      .number(10),
      .zero.marked(1)
    ),
    Binary(
      .number(10),
      .number(10).marked(2),
      .zero.marked(2)
    ),
    Binary(
      .number(10).marked(1),
      .number(10).marked(2),
      .zero.withMarks(CtyValueMarks(1, 2))
    ),
    Binary(
      mustParseNumber("967323432120515089486873574508975134568969931547"),
      .number(10),
      .number(7)
    ),

  ]

  static let absoluteCases: [Unary] = [
    Unary(
      .number(1),
      .number(1)
    ),
    Unary(
      .number(-1),
      .number(1)
    ),
    Unary(
      .number(0.5),
      .number(0.5)
    ),
    Unary(
      .number(-0.5),
      .number(0.5)
    ),
    Unary(
      .positiveInfinity,
      .positiveInfinity
    ),
    Unary(
      .negativeInfinity,
      .positiveInfinity
    ),
    Unary(
      .unknown(.number),
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.unknown(.number)))
      }
    ),
    Unary(
      .dynamic,
      .unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.unknown(.number)))
      }
    ),
    Unary(
      .number(-1).marked(1),
      .number(1).marked(1)
    ),

  ]

  static let getAttrCases: [GetAttrCase] = [
    GetAttrCase(
      .object([
        "greeting": .string("hello")
      ]),
      "greeting",
      .string("hello")
    ),
    GetAttrCase(
      .object([
        "greeting": .string("hello")
      ]),
      "greeting",
      .string("hello")
    ),
    GetAttrCase(
      .unknown(
        .object([
          "gr\u{00e9}eting": .string  // precombined é
        ])),
      "gre\u{0301}eting",  // e with combining acute accent
      .unknown(.string)
    ),
    GetAttrCase(
      .dynamic,
      "hello",
      .dynamic
    ),
    GetAttrCase(
      .object([
        "greeting": .string("hello")
      ]).marked(1),
      "greeting",
      .string("hello").marked(1)
    ),

  ]

  static let indexCases: [Binary] = try! [
    Binary(
      .list([.string("hello")]),
      .number(0),
      .string("hello")
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .number(1),
      .string("world")
    ),
    Binary(
      .list([.string("hello")]),
      .unknown(.number),
      .unknown(.string)
    ),
    Binary(
      .list([.string("hello")]),
      .dynamic,
      .unknown(.string)
    ),
    Binary(
      .unknown(.list(.string)),
      .number(0),
      .unknown(.string)
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .string("greeting"),
      .string("hello")
    ),
    Binary(
      .map(["gr\u{00e9}eting": .string("hello")]),  // precombined é
      .string("gre\u{0301}eting"),  // e with combining acute accent
      .string("hello")
    ),
    Binary(
      .map(["greeting": .true]),
      .unknown(.string),
      .unknown(.bool)
    ),
    Binary(
      .map(["greeting": .true]),
      .dynamic,
      .unknown(.bool)
    ),
    Binary(
      .unknown(.map(.string)),
      .string("greeting"),
      .unknown(.string)
    ),
    Binary(
      .dynamic,
      .string("hello"),
      .dynamic
    ),
    Binary(
      .dynamic,
      .number(0),
      .dynamic
    ),
    Binary(
      .tuple([.string("hello")]),
      .number(0),
      .string("hello")
    ),
    Binary(
      .tuple([.string("hello"), .number(5)]),
      .number(0),
      .string("hello")
    ),
    Binary(
      .tuple([.string("hello"), .number(5)]),
      .number(1),
      .number(5)
    ),
    Binary(
      .tuple([.string("hello"), .dynamic]),
      .number(0),
      .string("hello")
    ),
    Binary(
      .tuple([.string("hello"), .dynamic]),
      .number(1),
      .dynamic
    ),
    Binary(
      .tuple([.string("hello"), .unknown(.number)]),
      .number(0),
      .string("hello")
    ),
    Binary(
      .tuple([.string("hello"), .unknown(.number)]),
      .number(1),
      .unknown(.number)
    ),
    Binary(
      .tuple([.string("hello"), .unknown(.number)]),
      .unknown(.number),
      .dynamic
    ),
    Binary(
      .unknown(.tuple([.string])),
      .number(0),
      .unknown(.string)
    ),
    Binary(
      .list([.string("hello")]).marked(1),
      .number(0),
      .string("hello").marked(1)
    ),
    Binary(
      .list([.string("hello")]),
      .number(0).marked(1),
      .string("hello").marked(1)
    ),

  ]

  static let hasIndexCases: [Binary] = try! [
    Binary(
      .list([.string("hello")]),
      .number(0),
      .true
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .number(1),
      .true
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .number(2),
      .false
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .number(-1),
      .false
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .number(0.5),
      .false
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .string("greeting"),
      .false
    ),
    Binary(
      .list([.string("hello"), .string("world")]),
      .true,
      .false
    ),
    Binary(
      .list([.string("hello")]),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .list([.string("hello")]),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.list(.string)),
      .number(0),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.list(.string)),
      .string("hello"),
      .false
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .string("greeting"),
      .true
    ),
    Binary(
      .map(["gre\u{0301}eting": .string("hello")]),  // e with combining acute accent
      .string("gr\u{00e9}eting"),  // precombined é
      .true
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .string("grouting"),
      .false
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .string(""),
      .false
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .zero,
      .false
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .true,
      .false
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .unknown(.string),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .map(["greeting": .string("hello")]),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.map(.string)),
      .string("hello"),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.map(.string)),
      .number(0),
      .false
    ),
    Binary(
      .tuple([.string("hello")]),
      .number(0),
      .true
    ),
    Binary(
      .tuple([.string("hello"), .string("world")]),
      .number(1),
      .true
    ),
    Binary(
      .tuple([.string("hello"), .string("world")]),
      .number(2),
      .false
    ),
    Binary(
      .tuple([.string("hello"), .string("world")]),
      .number(-1),
      .false
    ),
    Binary(
      .tuple([.string("hello"), .string("world")]),
      .number(0.5),
      .false
    ),
    Binary(
      .tuple([.string("hello"), .string("world")]),
      .string("greeting"),
      .false
    ),
    Binary(
      .tuple([.string("hello"), .string("world")]),
      .true,
      .false
    ),
    Binary(
      .tuple([.string("hello")]),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.tuple([.string])),
      .number(0),
      .true
    ),
    Binary(
      .tuple([.string("hello")]),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .string("hello"),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .number(0),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .list([.string("hello")]).marked(1),
      .number(0),
      .true.marked(1)
    ),
    Binary(
      .list([.string("hello")]),
      .number(0).marked(1),
      .true.marked(1)
    ),

  ]

  static let forEachCases: [ForEachCase] = try! [
    ForEachCase(
      .emptyList(of: .string),
      [],
      false
    ),
    ForEachCase(
      .list([
        .number(1),
        .number(2),
      ]),
      [
        (.number(0), .number(1)),
        (.number(1), .number(2)),
      ],
      false
    ),
    ForEachCase(
      .list([
        .string("hey"),
        .string("stop"),
        .string("hey"),
      ]),
      [
        (.number(0), .string("hey")),
        (.number(1), .string("stop")),
      ],
      true
    ),
    ForEachCase(
      .emptySet(of: .string),
      [],
      false
    ),
    ForEachCase(
      .set([
        .number(1),
        .number(10),
        .number(2),
      ]),
      [
        // Numbers in sets are always iterated in numerical order.
        (.number(1), .number(1)),
        (.number(2), .number(2)),
        (.number(10), .number(10)),
      ],
      false
    ),
    ForEachCase(
      .set([
        .string("hi"),
        .string("stop"),
        .string("zzz"),
      ]),
      [
        // Strings in sets are always iterated in lexicographical order.
        (.string("hi"), .string("hi")),
        (.string("stop"), .string("stop")),
      ],
      true
    ),
    ForEachCase(
      .map([
        "second": .number(2),
        "first": .number(1),
      ]),
      [
        (.string("first"), .number(1)),
        (.string("second"), .number(2)),
      ],
      false
    ),
    ForEachCase(
      .map([
        "item2": .string("value2"),
        "item1": .string("stop"),
        "item0": .string("value0"),
      ]),
      [
        (.string("item0"), .string("value0")),
        (.string("item1"), .string("stop")),
      ],
      true
    ),
    ForEachCase(
      .emptyTuple,
      [],
      false
    ),
    ForEachCase(
      .tuple([
        .string("hello"),
        .number(2),
      ]),
      [
        (.number(0), .string("hello")),
        (.number(1), .number(2)),
      ],
      false
    ),
    ForEachCase(
      .tuple([
        .number(5),
        .string("stop"),
        .true,
      ]),
      [
        (.number(0), .number(5)),
        (.number(1), .string("stop")),
      ],
      true
    ),
    ForEachCase(
      .emptyObject,
      [],
      false
    ),
    ForEachCase(
      .object([
        "bool": .true,
        "string": .string("hello"),
      ]),
      [
        (.string("bool"), .true),
        (.string("string"), .string("hello")),
      ],
      false
    ),

  ]

  static let notCases: [Unary] = [
    Unary(
      .true,
      .false
    ),
    Unary(
      .false,
      .true
    ),
    Unary(
      .unknown(.bool),
      .unknown(.bool).refinedAsNotNull()
    ),
    Unary(
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Unary(
      .true.marked(1),
      .false.marked(1)
    ),

  ]

  static let andCases: [Binary] = [
    Binary(
      .false,
      .false,
      .false
    ),
    Binary(
      .false,
      .true,
      .false
    ),
    Binary(
      .true,
      .false,
      .false
    ),
    Binary(
      .true,
      .true,
      .true
    ),
    Binary(
      .unknown(.bool),
      .unknown(.bool),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .true,
      .unknown(.bool),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.bool),
      .true,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .false,
      .unknown(.bool),
      .false
    ),
    Binary(
      .unknown(.bool),
      .false,
      .false
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .true,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .true,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .false,
      .dynamic,
      .false
    ),
    Binary(
      .dynamic,
      .false,
      .false
    ),
    Binary(
      .true.marked(1),
      .true,
      .true.marked(1)
    ),
    Binary(
      .true,
      .true.marked(1),
      .true.marked(1)
    ),
    Binary(
      .true.marked(1),
      .true.marked(1),
      .true.marked(1)
    ),

  ]

  static let orCases: [Binary] = [
    Binary(
      .false,
      .false,
      .false
    ),
    Binary(
      .false,
      .true,
      .true
    ),
    Binary(
      .true,
      .false,
      .true
    ),
    Binary(
      .true,
      .true,
      .true
    ),
    Binary(
      .unknown(.bool),
      .unknown(.bool),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .true,
      .unknown(.bool),
      .true
    ),
    Binary(
      .unknown(.bool),
      .true,
      .true
    ),
    Binary(
      .false,
      .unknown(.bool),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.bool),
      .false,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .true,
      .dynamic,
      .true
    ),
    Binary(
      .dynamic,
      .true,
      .true
    ),
    Binary(
      .false,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .false,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .true.marked(1),
      .false,
      .true.marked(1)
    ),
    Binary(
      .true,
      .false.marked(1),
      .true.marked(1)
    ),
    Binary(
      .true.marked(1),
      .false.marked(1),
      .true.marked(1)
    ),

  ]

  static let lessThanCases: [Binary] = [
    Binary(
      .number(0),
      .number(1),
      .true
    ),
    Binary(
      .number(1),
      .number(0),
      .false
    ),
    Binary(
      .number(0),
      .number(0),
      .false
    ),
    Binary(
      .number(0.1),
      .number(0.2),
      .true
    ),
    Binary(
      .number(0.2),
      .number(0.1),
      .false
    ),
    Binary(
      .number(0),
      .number(0.2),
      .true
    ),
    Binary(
      .number(0.2),
      .number(0),
      .false
    ),
    Binary(
      .number(0.2),
      .number(0.2),
      .false
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(to: .inclusive(.zero)) },
      .number(1),
      .true  // Deduction from the refinement
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .number(1),
      .false  // Deduction from the refinement
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(0).marked(1),
      .number(1),
      .true.marked(1)
    ),
    Binary(
      .number(0),
      .number(1).marked(1),
      .true.marked(1)
    ),
    Binary(
      .number(0).marked(1),
      .number(1).marked(1),
      .true.marked(1)
    ),

  ]

  static let greaterThanCases: [Binary] = [
    Binary(
      .number(0),
      .number(1),
      .false
    ),
    Binary(
      .number(1),
      .number(0),
      .true
    ),
    Binary(
      .number(0),
      .number(0),
      .false
    ),
    Binary(
      .number(0.1),
      .number(0.2),
      .false
    ),
    Binary(
      .number(0.2),
      .number(0.1),
      .true
    ),
    Binary(
      .number(0),
      .number(0.2),
      .false
    ),
    Binary(
      .number(0.2),
      .number(0),
      .true
    ),
    Binary(
      .number(0.2),
      .number(0.2),
      .false
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) },
      .number(1),
      .true  // Deduction based on the refinements
    ),
    Binary(
      .unknown(.number).refined { $0.limitNumber(to: .inclusive(.number(0))) },
      .number(1),
      .false  // Deduction based on the refinements
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1).marked(1),
      .number(0),
      .true.marked(1)
    ),
    Binary(
      .number(1),
      .number(0).marked(1),
      .true.marked(1)
    ),
    Binary(
      .number(1).marked(1),
      .number(0).marked(1),
      .true.marked(1)
    ),

  ]

  static let lessThanOrEqualToCases: [Binary] = [
    Binary(
      .number(0),
      .number(1),
      .true
    ),
    Binary(
      .number(1),
      .number(0),
      .false
    ),
    Binary(
      .number(0),
      .number(0),
      .true
    ),
    Binary(
      .number(0.1),
      .number(0.2),
      .true
    ),
    Binary(
      .number(0.2),
      .number(0.1),
      .false
    ),
    Binary(
      .number(0),
      .number(0.2),
      .true
    ),
    Binary(
      .number(0.2),
      .number(0),
      .false
    ),
    Binary(
      .number(0.2),
      .number(0.2),
      .true
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(0).marked(1),
      .number(1),
      .true.marked(1)
    ),
    Binary(
      .number(0),
      .number(1).marked(1),
      .true.marked(1)
    ),
    Binary(
      .number(0).marked(1),
      .number(1).marked(1),
      .true.marked(1)
    ),

  ]

  static let greaterThanOrEqualToCases: [Binary] = [
    Binary(
      .number(0),
      .number(1),
      .false
    ),
    Binary(
      .number(1),
      .number(0),
      .true
    ),
    Binary(
      .number(0),
      .number(0),
      .true
    ),
    Binary(
      .number(0.1),
      .number(0.2),
      .false
    ),
    Binary(
      .number(0.2),
      .number(0.1),
      .true
    ),
    Binary(
      .number(0),
      .number(0.2),
      .false
    ),
    Binary(
      .number(0.2),
      .number(0),
      .true
    ),
    Binary(
      .number(0.2),
      .number(0.2),
      .true
    ),
    Binary(
      .unknown(.number),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .unknown(.number),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .unknown(.number),
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(1),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .number(1),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .number(0).marked(1),
      .number(1),
      .false.marked(1)
    ),
    Binary(
      .number(0),
      .number(1).marked(1),
      .false.marked(1)
    ),
    Binary(
      .number(0).marked(1),
      .number(1).marked(1),
      .false.marked(1)
    ),

  ]

  static let hasWhollyKnownTypeCases: [WhollyCase] = try! [
    WhollyCase(
      .dynamic,
      false
    ),
    WhollyCase(
      .object([
        "dyn": .dynamic
      ]),
      false
    ),
    WhollyCase(
      .null(
        .object([
          "dyn": .dynamic
        ])),
      true
    ),
    WhollyCase(
      .tuple([
        .string("a"),
        .null(.dynamic),
      ]),
      true
    ),
    WhollyCase(
      .list([
        .object([
          "null": .null(.dynamic)
        ])
      ]),
      true
    ),
    WhollyCase(
      .list([
        .null(
          .object([
            "dyn": .dynamic
          ]))
      ]),
      true
    ),
    WhollyCase(
      .object([
        "tuple": .tuple([
          .string("a"),
          .null(.dynamic),
        ])
      ]),
      true
    ),
    WhollyCase(
      .object([
        "tuple": .tuple([
          .object([
            "dyn": .dynamic
          ])
        ])
      ]),
      false
    ),

  ]

  static let hasElementCases: [Binary] = try! [
    Binary(
      .emptySet(of: .string),
      .string("hello"),
      .false
    ),
    Binary(
      .set([
        .string("hello")
      ]),
      .string("hello"),
      .true
    ),
    Binary(
      .set([
        .string("hello"),
        .string("world"),
      ]),
      .string("hello"),
      .true
    ),
    Binary(
      .set([
        .string("hello"),
        .string("world"),
      ]),
      .string("hi"),
      .false
    ),
    Binary(
      .set([
        .string("hello"),
        .unknown(.string),
      ]),
      .string("hello"),
      .true  // "hello" is definitely present regardless of what the unknown value is
    ),
    Binary(
      .set([
        .string("hello"),
        .unknown(.string),
      ]),
      .string("world"),
      .unknown(.bool).refinedAsNotNull()  // The unknown value might turn out to be "world"
    ),
    Binary(
      .set([
        .unknown(.string)
      ]),
      .string("world"),
      .unknown(.bool).refinedAsNotNull()  // The unknown value might turn out to be "world"
    ),
    Binary(
      .set([
        .unknown(.string),
        .unknown(.string),
      ]),
      .string("world"),
      .unknown(.bool).refinedAsNotNull()  // One of the unknown values might turn out to be "world"
    ),
    Binary(
      .set([
        .string("hello"),
        .unknown(.string),
      ]),
      .true,
      .false  // A set of string cannot possibly contain a bool
    ),
    Binary(
      .set([
        .string("hello"),
        .unknown(.string),
      ]),
      .unknown(.string),
      // The unknowns are placeholders for values, not values themselves, so the presence of an unknown
      // in the set doesn't cause this to return true: there's no guarantee that both of the unknowns
      // above will be equal once finalized.
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .set([
        .string("hello"),
        .string("world"),
      ]),
      .unknown(.string),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .set([
        .string("hello"),
        .string("world"),
      ]),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .dynamic,
      .string("hello"),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .set([
        .null(.dynamic)
      ]),
      .null(.dynamic),
      .true
    ),
    Binary(
      .set([
        .dynamic
      ]),
      .null(.dynamic),
      .unknown(.bool).refinedAsNotNull()
    ),
    Binary(
      .set([
        .dynamic
      ]),
      .dynamic,
      .unknown(.bool).refinedAsNotNull()
    ),

  ]

  static let elementsCases: [ElementsCase] = try! [
    ElementsCase(
      .emptyList(of: .string),
      []
    ),
    ElementsCase(
      .list([
        .string("hello"),
        .string("world"),
      ]),
      [
        (.number(0), .string("hello")),
        (.number(1), .string("world")),
      ]
    ),
    ElementsCase(
      .tuple([
        .string("hello"),
        .string("world"),
      ]),
      [
        (.number(0), .string("hello")),
        (.number(1), .string("world")),
      ]
    ),
    ElementsCase(
      .set([
        .string("hello"),
        .string("world"),
      ]),
      [
        // When the element type is string, the results are returned
        // in lexicographical order. Otherwise the order is unspecified.
        (.string("hello"), .string("hello")),
        (.string("world"), .string("world")),
      ]
    ),
    ElementsCase(
      .map([
        "greeting": .string("hello"),
        "greetee": .string("world"),
      ]),
      [
        (.string("greetee"), .string("world")),
        (.string("greeting"), .string("hello")),
      ]
    ),
    ElementsCase(
      .object([
        "greeting": .string("hello"),
        "greetee": .string("world"),
      ]),
      [
        (.string("greetee"), .string("world")),
        (.string("greeting"), .string("hello")),
      ]
    ),

  ]

  @Test("TestValueEquals", arguments: equalsCases)
  func valueEquals(_ test: Binary) {
    #expect(test.lhs.isEqual(to: test.rhs) == test.want)
  }

  @Test("TestValueRawEquals", arguments: rawEqualsCases)
  func valueRawEquals(_ test: RawBinary) {
    #expect((test.lhs == test.rhs) == test.want)
  }

  @Test("TestValueAdd", arguments: addCases)
  func valueAdd(_ test: Binary) throws {
    #expect(try test.lhs.adding(test.rhs) == test.want)
  }

  @Test("TestValueSubtract", arguments: subtractCases)
  func valueSubtract(_ test: Binary) throws {
    #expect(try test.lhs.subtracting(test.rhs) == test.want)
  }

  @Test("TestValueNegate", arguments: negateCases)
  func valueNegate(_ test: Unary) {
    #expect(test.value.negated() == test.want)
  }

  @Test("TestValueMultiply", arguments: multiplyCases)
  func valueMultiply(_ test: Binary) throws {
    #expect(try test.lhs.multiplied(by: test.rhs) == test.want)
  }

  @Test("TestValueDivide", arguments: divideCases)
  func valueDivide(_ test: Binary) throws {
    #expect(try test.lhs.divided(by: test.rhs) == test.want)
  }

  @Test("TestValueModulo", arguments: moduloCases)
  func valueModulo(_ test: Binary) throws {
    #expect(try test.lhs.truncatingRemainder(dividingBy: test.rhs) == test.want)
  }

  @Test("TestValueAbsolute", arguments: absoluteCases)
  func valueAbsolute(_ test: Unary) {
    #expect(test.value.magnitude == test.want)
  }

  @Test("TestValueGetAttr", arguments: getAttrCases)
  func valueGetAttr(_ test: GetAttrCase) {
    #expect(test.value.attribute(named: test.name) == test.want)
  }

  // The ID of each case uses the `%#v` text of the key.
  @Test("TestValueIndex", arguments: indexCases)
  func valueIndex(_ test: Binary) {
    #expect(test.lhs.element(at: test.rhs) == test.want)
  }

  @Test("TestValueHasIndex", arguments: hasIndexCases)
  func valueHasIndex(_ test: Binary) {
    #expect(test.lhs.hasElement(at: test.rhs) == test.want)
  }

  @Test("TestValueForEachElement", arguments: forEachCases)
  func valueForEachElement(_ test: ForEachCase) {
    // The test stops the iteration with a break out of the loop over
    // the elements.
    var calls: [(key: CtyValue, value: CtyValue)] = []
    var stopped = false
    for (key, element) in test.value.elements {
      calls.append((key, element))
      if element == .string("stop") {
        stopped = true
        break
      }
    }
    #expect(calls.map(\.key) == test.want.map(\.key))
    #expect(calls.map(\.value) == test.want.map(\.value))
    #expect(stopped == test.stopped)
  }

  @Test("TestValueNot", arguments: notCases)
  func valueNot(_ test: Unary) {
    #expect(test.value.not() == test.want)
  }

  @Test("TestValueAnd", arguments: andCases)
  func valueAnd(_ test: Binary) {
    #expect(test.lhs.and(test.rhs) == test.want)
  }

  @Test("TestValueOr", arguments: orCases)
  func valueOr(_ test: Binary) {
    #expect(test.lhs.or(test.rhs) == test.want)
  }

  @Test("TestLessThan", arguments: lessThanCases)
  func lessThan(_ test: Binary) {
    #expect(test.lhs.isLess(than: test.rhs) == test.want)
  }

  @Test("TestGreaterThan", arguments: greaterThanCases)
  func greaterThan(_ test: Binary) {
    #expect(test.lhs.isGreater(than: test.rhs) == test.want)
  }

  @Test("TestLessThanOrEqualTo", arguments: lessThanOrEqualToCases)
  func lessThanOrEqualTo(_ test: Binary) {
    #expect(test.lhs.isLessThanOrEqual(to: test.rhs) == test.want)
  }

  @Test("TestGreaterThanOrEqualTo", arguments: greaterThanOrEqualToCases)
  func greaterThanOrEqualTo(_ test: Binary) {
    #expect(test.lhs.isGreaterThanOrEqual(to: test.rhs) == test.want)
  }

  static let debugStringCases: [(CtyValue, String)] = try! [
    (.null(.dynamic), "cty.NullVal(cty.DynamicPseudoType)"),
    (.null(.string), "cty.NullVal(cty.String)"),
    (.null(.tuple([.string, .bool])), "cty.NullVal(cty.Tuple([]cty.Type{cty.String, cty.Bool}))"),
    (.unknown(.dynamic), "cty.DynamicVal"),
    (.unknown(.string), "cty.UnknownVal(cty.String)"),
    (
      .unknown(.tuple([.string, .bool])),
      "cty.UnknownVal(cty.Tuple([]cty.Type{cty.String, cty.Bool}))"
    ),
    (.unknown(.string).refinedAsNotNull(), "cty.UnknownVal(cty.String).RefineNotNull()"),
    (
      .unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix("a-")
      },
      #"cty.UnknownVal(cty.String).Refine().NotNull().StringPrefixFull("a-").NewValue()"#
    ),
    (
      // The last character of the prefix is dropped, in case the next
      // character is a combining diacritic.
      .unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix("foo")
      },
      #"cty.UnknownVal(cty.String).Refine().NotNull().StringPrefixFull("fo").NewValue()"#
    ),
    (.unknown(.bool).refinedAsNotNull(), "cty.UnknownVal(cty.Bool).RefineNotNull()"),
    (
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.unknown(.number)))
      },
      "cty.UnknownVal(cty.Number).Refine().NumberLowerBound(cty.NumberIntVal(0), true).NewValue()"
    ),
    (
      .unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
      },
      "cty.UnknownVal(cty.Number).Refine().NumberLowerBound(cty.NumberIntVal(0), true)"
        + ".NumberUpperBound(cty.NumberIntVal(1), true).NewValue()"
    ),
    (.string(""), #"cty.StringVal("")"#),
    (.string("hello"), #"cty.StringVal("hello")"#),
    (.zero, "cty.NumberIntVal(0)"),
    (.number(1.2), "cty.NumberFloatVal(1.2)"),
    // The input was a float, but its value is a whole number.
    (.number(1.0), "cty.NumberIntVal(1)"),
    (
      mustParseNumber("3.14159265358979323846264338327950288419716939937510582097494459"),
      #"cty.MustParseNumberVal("3.14159265358979323846264338327950288419716939937510582097494459")"#
    ),
    (.true, "cty.True"),
    (.false, "cty.False"),
    (.emptyList(of: .string), "cty.ListValEmpty(cty.String)"),
    (.emptyList(of: .list(.string)), "cty.ListValEmpty(cty.List(cty.String))"),
    (.list([.true]), "cty.ListVal([]cty.Value{cty.True})"),
    (.emptySet(of: .string), "cty.SetValEmpty(cty.String)"),
    (.emptySet(of: .map(.string)), "cty.SetValEmpty(cty.Map(cty.String))"),
    (.set([.true]), "cty.SetVal([]cty.Value{cty.True})"),
    (.emptyTuple, "cty.EmptyTupleVal"),
    (.tuple([]), "cty.EmptyTupleVal"),
    (.tuple([.true]), "cty.TupleVal([]cty.Value{cty.True})"),
    (.emptyMap(of: .string), "cty.MapValEmpty(cty.String)"),
    (.emptyMap(of: .set(.string)), "cty.MapValEmpty(cty.Set(cty.String))"),
    (.map(["boop": .true]), #"cty.MapVal(map[string]cty.Value{"boop":cty.True})"#),
    (.emptyObject, "cty.EmptyObjectVal"),
    (.object([:]), "cty.EmptyObjectVal"),
    (.object(["foo": .true]), #"cty.ObjectVal(map[string]cty.Value{"foo":cty.True})"#),
  ]

  @Test("TestValueDebugString", arguments: debugStringCases)
  func valueDebugString(_ value: CtyValue, _ want: String) {
    #expect(goText(value) == want)
  }

  @Test("TestHasWhollyKnownType", arguments: hasWhollyKnownTypeCases)
  func hasWhollyKnownType(_ test: WhollyCase) {
    #expect(test.value.hasWhollyKnownType == test.want)
  }

  @Test("TestHasElement", arguments: hasElementCases)
  func hasElement(_ test: Binary) {
    #expect(test.lhs.contains(test.rhs) == test.want)
  }

  @Test("TestElements", arguments: elementsCases)
  func elements(_ test: ElementsCase) {
    let got = Array(test.value.elements)
    #expect(got.map(\.key) == test.want.map(\.key))
    #expect(got.map(\.value) == test.want.map(\.value))
  }

  @Test("TestFloatCopy")
  func floatCopy() {
    // The number reads give values, not references, so this checks
    // that the reads leave the value as it was.
    let value = CtyValue.number(1.9)
    let before = value.debugDescription
    _ = value.doubleValue
    _ = value.decimalString
    #expect(value.debugDescription == before)
  }

  // The operations that walk nested values work on values nested
  // deeper than a recursive walk can handle.
  @Test func deeplyNestedValues() throws {
    var a = CtyValue.string("deep")
    var b = CtyValue.string("deep")
    var c = CtyValue.string("other")
    var u = CtyValue.unknown(.string)
    for i in 0..<100_000 {
      a = try i % 2 == 0 ? .list([a]) : .object(["a": a])
      b = try i % 2 == 0 ? .list([b]) : .object(["a": b])
      c = try i % 2 == 0 ? .list([c]) : .object(["a": c])
      u = try i % 2 == 0 ? .list([u]) : .object(["a": u])
    }
    #expect(a.isEqual(to: b) == .true)
    #expect(a.isEqual(to: c) == .false)
    #expect(a.isNotEqual(to: c) == .true)
    #expect(a.isEqual(to: u) == .unknown(.bool).refinedAsNotNull())
    #expect(a.marked("m").isEqual(to: b) == CtyValue.true.marked("m"))
    let text = a.debugDescription
    #expect(text.hasSuffix(String(repeating: "]}", count: 50_000) + ")"))
    #expect(text.contains(#"["deep"]"#))
  }

  // Equality of sets in sets compares the elements of each
  // inner set through the rules of that set.
  // Here a 512 KiB thread compares sets nested 500 deep, with lists
  // between them. The innermost values are unknown, so the
  // comparison goes to the bottom and is false, as in go-cty. (Equal sets
  // in sets take time exponential in their depth, because each
  // level checks both directions.)
  @Test func deeplyNestedSetsOnASmallStack() async throws {
    func nested(_ innermost: CtyValue) throws -> CtyValue {
      var value = innermost
      for i in 0..<1_000 {
        value = try i % 2 == 0 ? .set([value]) : .list([value])
      }
      return value
    }
    let a = try nested(.unknown(.string))
    let b = try nested(.unknown(.string))
    let results = await onSmallStack((a, b)) { a, b in
      // The set is built here, so that its elements compare on the small
      // stack. If it cannot be built, the count is 0 and the test fails.
      [
        a.isEqual(to: b), a.isNotEqual(to: b),
        .number((try? CtyValue.set([a, b]))?.elementCount ?? 0),
      ]
    }
    #expect(results == [.false, .true, .number(2)])
  }

  // Raw equality goes through each kind of collection and structure
  // without growing the stack. Here a 512 KiB thread compares values
  // nested 1,000 deep, with sets, lists, maps, tuples and objects in
  // turn, and with marks and capsules at the bottom.
  @Test func rawEqualityOfDeeplyNestedValuesOnASmallStack() async throws {
    let capsuleType = CtyType.capsule(
      "thing", Int.self,
      operations: CtyCapsuleOperations(rawEquals: { a, b in a as! Int == b as! Int }))
    func nested(_ innermost: CtyValue) throws -> CtyValue {
      var value = innermost
      for i in 0..<1_000 {
        switch i % 5 {
        case 0: value = try .set([value])
        case 1: value = try .list([value])
        case 2: value = try .map(["k": value])
        case 3: value = .tuple([.true, value])
        default: value = .object(["a": value, "b": .number(Int64(i))])
        }
      }
      return value
    }
    func leaf(_ n: Int, mark: String) -> CtyValue {
      .tuple([.string("x").marked(mark), .capsule(capsuleType, n), .unknown(.number)])
    }
    let values = try [
      nested(leaf(1, mark: "a")), nested(leaf(1, mark: "a")),
      nested(leaf(2, mark: "a")), nested(leaf(1, mark: "b")),
    ]
    let results = await onSmallStack(values) { values in
      values.dropFirst().map { values[0] == $0 }
    }
    #expect(results == [true, false, false])
  }

  // Equals goes through each kind of collection and structure without
  // growing the stack. Here a 512 KiB thread compares values nested 1,000
  // deep. A set that holds an unknown value, at any depth, is equal to no
  // set, so the unknown leaf gives false with sets and unknown without.
  // (Equal sets in sets take time exponential in their depth, so only
  // the values without sets are equal.)
  @Test func equalsOfDeeplyNestedValuesOnASmallStack() async throws {
    let capsuleType = CtyType.capsule(
      "thing", Int.self,
      operations: CtyCapsuleOperations(
        equals: { a, b in .bool(a as! Int == b as! Int) },
        rawEquals: { a, b in a as! Int == b as! Int }))
    func nested(_ innermost: CtyValue, sets: Bool) throws -> CtyValue {
      var value = innermost
      for i in 0..<1_000 {
        switch i % 5 {
        case 0: value = try sets ? .set([value]) : .list([value])
        case 1: value = try .list([value])
        case 2: value = try .map(["k": value])
        case 3: value = .tuple([.true, value])
        default: value = .object(["a": value, "b": .number(Int64(i))])
        }
      }
      return value
    }
    func leaf(_ n: Int, _ last: CtyValue = .number(3)) -> CtyValue {
      .tuple([.string("x"), .capsule(capsuleType, n), last])
    }
    let pairs = try [
      (nested(leaf(1), sets: false), nested(leaf(1), sets: false)),
      (nested(leaf(1), sets: false), nested(leaf(2), sets: false)),
      (nested(leaf(1), sets: false), nested(leaf(1, .unknown(.number)), sets: false)),
      (nested(leaf(1), sets: true), nested(leaf(2), sets: true)),
      (nested(leaf(1), sets: true), nested(leaf(1, .unknown(.number)), sets: true)),
    ]
    let results = await onSmallStack(pairs) { pairs in
      pairs.map { $0.0.isEqual(to: $0.1) }
    }
    #expect(results == [.true, .false, .unknown(.bool).refinedAsNotNull(), .false, .false])
  }

  // Arithmetic on unknown numbers whose bounds are
  // infinities. The results are those of go-cty, which recovers the
  // panics of the operations on the bounds.
  @Test func rangeArithmeticWithInfiniteBounds() throws {
    let u01 = CtyValue.unknown(.number).refined {
      $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
    }
    let u23 = CtyValue.unknown(.number).refined {
      $0.limitNumber(from: .inclusive(.number(2)), to: .inclusive(.number(3)))
    }
    let ge1 = CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(1))) }
    let ge2 = CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(2))) }
    let le0 = CtyValue.unknown(.number).refined { $0.limitNumber(to: .inclusive(.number(0))) }
    let unbounded = CtyValue.unknown(.number).refinedAsNotNull()

    #expect(try u01.multiplied(by: .unknown(.number)) == unbounded)
    #expect(
      try goText(u01.multiplied(by: u23))
        == "cty.UnknownVal(cty.Number).Refine().NotNull().NumberLowerBound(cty.NumberIntVal(0), true)"
        + ".NumberUpperBound(cty.NumberIntVal(3), true).NewValue()")
    #expect(try ge1.subtracting(ge2) == unbounded)
    #expect(try ge1.adding(le0) == unbounded)
    #expect(
      try goText(ge1.adding(ge2))
        == "cty.UnknownVal(cty.Number).Refine().NotNull().NumberLowerBound(cty.NumberIntVal(3), true)"
        + ".NewValue()")
    #expect(try CtyValue.number(0).multiplied(by: ge1) == unbounded)
  }

  // Number arithmetic at the precisions of go-cty. The results
  // are those of go-cty.
  @Test func numberArithmeticPrecision() throws {
    #expect(
      try goText(mustParseNumber("1e300").multiplied(by: mustParseNumber("1e300")))
        == "cty.NumberIntVal(1e+600)")
    #expect(
      try goText(mustParseNumber("0.1").adding(mustParseNumber("0.2")))
        == #"cty.MustParseNumberVal("0.3")"#)
    #expect(
      try goText(CtyValue.number(0.1).adding(.number(0.2)))
        == "cty.NumberFloatVal(0.30000000000000004)")
    #expect(
      try goText(mustParseNumber("1e100").adding(mustParseNumber("1e-100")))
        == "cty.NumberIntVal(1e+100)")
    #expect(
      try goText(mustParseNumber("18446744073709551616").subtracting(.number(1)))
        == "cty.NumberIntVal(1.8446744073709551615e+19)")
    #expect(
      try goText(CtyValue.number(-7.5).truncatingRemainder(dividingBy: .number(2)))
        == "cty.NumberFloatVal(-1.5)")
    #expect(
      try goText(
        mustParseNumber("123456789012345678901234567890.5").truncatingRemainder(
          dividingBy: mustParseNumber("7.25")
        )) == "cty.NumberIntVal(7)")
    #expect(
      goText(mustParseNumber("-0.1").magnitude) == #"cty.MustParseNumberVal("0.1")"#)
  }

  // Only .zero, .positiveInfinity and .negativeInfinity, and their copies,
  // take the shortcuts of multiplication and modulo. Another zero or
  // infinity, such as `.number(0.0)`, does not, as in go-cty.
  @Test func identityOfZeroAndTheInfinities() throws {
    let unknown = CtyValue.unknown(.number)
    #expect(try CtyValue.number(0.0).multiplied(by: unknown) == unknown.refinedAsNotNull())
    #expect(try CtyValue.number(0).multiplied(by: unknown) == unknown.refinedAsNotNull())
    #expect(try CtyValue.zero.multiplied(by: unknown) == .zero)
    #expect(try unknown.multiplied(by: .zero) == .zero)
    #expect(try CtyValue.zero.marked("m").multiplied(by: unknown) == CtyValue.zero.marked("m"))
    #expect(try CtyValue.list([.zero]).element(at: .number(0)).multiplied(by: unknown) == .zero)
    #expect(
      try CtyValue.positiveInfinity.truncatingRemainder(dividingBy: .number(2)) == .positiveInfinity
    )
    #expect(
      try CtyValue.number(2).truncatingRemainder(dividingBy: .negativeInfinity) == .negativeInfinity
    )
    #expect(
      try CtyValue.number(Double.infinity).truncatingRemainder(dividingBy: .positiveInfinity)
        == .positiveInfinity)
    // The result is an infinity that is not .positiveInfinity itself when
    // the divisor is zero.
    #expect(
      try CtyValue.number(Double.infinity).truncatingRemainder(dividingBy: .number(0))
        == .positiveInfinity)
    // A refinement drops only cty.NegativeInfinity as a lower bound.
    let other = unknown.refined { $0.limitNumber(from: .inclusive(.number(-Double.infinity))) }
    let same = unknown.refined { $0.limitNumber(from: .inclusive(.negativeInfinity)) }
    #expect(
      goText(other)
        == "cty.UnknownVal(cty.Number).Refine().NumberLowerBound(cty.NumberFloatVal(-Inf), true).NewValue()"
    )
    #expect(goText(same) == "cty.UnknownVal(cty.Number).Refine().NewValue()")
    #expect(other != same)
  }

  // Arithmetic that has no number result throws, with the error of the
  // go-cty function for the operation.
  @Test func arithmeticWithoutANumberResultThrows() {
    #expect(throws: CtyError("can't compute sum of opposing infinities")) {
      try CtyValue.positiveInfinity.adding(.negativeInfinity)
    }
    #expect(throws: CtyError("can't compute sum of opposing infinities")) {
      try CtyValue.number(-Double.infinity).marked("m").adding(.number(Double.infinity))
    }
    #expect(throws: CtyError("can't subtract infinity from itself")) {
      try CtyValue.negativeInfinity.subtracting(.negativeInfinity)
    }
    #expect(throws: CtyError("can't subtract infinity from itself")) {
      try CtyValue.number(Double.infinity).subtracting(.positiveInfinity)
    }
    #expect(throws: CtyError("can't multiply zero by infinity")) {
      try CtyValue.zero.multiplied(by: .positiveInfinity)
    }
    #expect(throws: CtyError("can't multiply zero by infinity")) {
      try CtyValue.number(-Double.infinity).multiplied(by: .number(0.0).marked("m"))
    }
    #expect(throws: CtyError("can't divide zero by zero or infinity by infinity")) {
      try CtyValue.number(0).divided(by: .zero)
    }
    #expect(throws: CtyError("can't divide zero by zero or infinity by infinity")) {
      try CtyValue.negativeInfinity.divided(by: .number(Double.infinity))
    }
  }

  // Modulo throws for operands whose remainder is not a number. Only
  // .positiveInfinity and .negativeInfinity, and their copies, take the
  // shortcut through multiplication, so other infinities fail in the
  // division.
  @Test func moduloWithoutANumberResultThrows() {
    let zeroAndInfinity = CtyError("can't use modulo with zero and infinity")
    #expect(throws: zeroAndInfinity) {
      try CtyValue.positiveInfinity.truncatingRemainder(dividingBy: .number(0))
    }
    #expect(throws: zeroAndInfinity) {
      try CtyValue.number(0).truncatingRemainder(dividingBy: .negativeInfinity)
    }
    #expect(throws: zeroAndInfinity) {
      try CtyValue.number(2).truncatingRemainder(dividingBy: .number(Double.infinity))
    }
    #expect(throws: zeroAndInfinity) {
      try CtyValue.number(Double.infinity).truncatingRemainder(
        dividingBy: .number(-Double.infinity))
    }
    let infiniteDividend = CtyError(
      "can't use modulo with an infinite dividend and a finite divisor")
    #expect(throws: infiniteDividend) {
      try CtyValue.number(Double.infinity).truncatingRemainder(dividingBy: .number(2))
    }
    #expect(throws: infiniteDividend) {
      try CtyValue.number(-Double.infinity).marked("m").truncatingRemainder(dividingBy: .number(-2))
    }
  }

  // The order of the results of the elements in equals, and
  // other results of go-cty.
  @Test func moreReferenceResults() throws {
    #expect(goText(CtyValue.string("a").marked(1)) == #"cty.StringVal("a").Mark(1)"#)
    #expect(
      goText(CtyValue.string("a").withMarks(CtyValueMarks("x")))
        == #"cty.StringVal("a").Mark("x")"#)
    #expect(
      try goText(
        CtyValue.object([
          "b": .list([CtyValue.string("x").marked("m")]), "a": .map(["k": .true]),
        ]))
        == #"cty.ObjectVal(map[string]cty.Value{"a":cty.MapVal(map[string]cty.Value{"k":cty.True}), "#
        + #""b":cty.ListVal([]cty.Value{cty.StringVal("x").Mark("m")})})"#)
    // The first element that is not equal decides the result.
    #expect(
      try CtyValue.list([.unknown(.string), .string("a")]).isEqual(
        to:
          .list([.string("b"), .string("b")]))
        == .unknown(.bool).refinedAsNotNull())
    #expect(
      try CtyValue.list([.string("a"), .unknown(.string)]).isEqual(
        to:
          .list([.string("b"), .string("b")]))
        == .false)
    // A map with no element for the key gives a null value.
    #expect(try CtyValue.map(["a": .true]).element(at: .string("b")) == .null(.bool))
  }
}
