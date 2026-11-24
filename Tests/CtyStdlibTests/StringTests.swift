import Cty
import CtyStdlib
import Testing

private let unknownString = CtyValue.unknown(.string).refinedAsNotNull()

@Test(
  "TestUpper",
  arguments: [
    Unary(.string("hello"), .string("HELLO")),
    Unary(.string("HELLO"), .string("HELLO")),
    Unary(.string(""), .string("")),
    Unary(.string("1"), .string("1")),
    Unary(.string("жж"), .string("ЖЖ")),
    Unary(.string("noël"), .string("NOËL")),
    // Go case conversion does not change this ligature.
    Unary(.string("baﬄe"), .string("BAﬄE")),
    Unary(.string("😸😾"), .string("😸😾")),
    Unary(.unknown(.string), unknownString),
    Unary(.dynamic, unknownString),
    Unary(CtyValue.string("hello").marked(CtyMark(1)), CtyValue.string("HELLO").marked(CtyMark(1))),
  ])
func upper(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.upper(test.input)
  }
}

@Test(
  "TestLower",
  arguments: [
    Unary(.string("HELLO"), .string("hello")),
    Unary(.string("hello"), .string("hello")),
    Unary(.string(""), .string("")),
    Unary(.string("1"), .string("1")),
    Unary(.string("ЖЖ"), .string("жж")),
    Unary(.unknown(.string), unknownString),
    Unary(.dynamic, unknownString),
  ])
func lower(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.lower(test.input)
  }
}

@Test(
  "TestReverse",
  arguments: [
    Unary(.string("hello"), .string("olleh")),
    Unary(.string(""), .string("")),
    Unary(.string("1"), .string("1")),
    Unary(.string("Живой Журнал"), .string("ланруЖ йовиЖ")),
    // The dieresis here is intentionally a combining ligature.
    Unary(.string("noe\u{308}l"), .string("le\u{308}on")),
    // The Es in this string has three combining acute accents. NFC
    // normalization cannot collapse it into a single precombined code
    // point.
    Unary(
      .string("we\u{301}\u{301}\u{301}e\u{301}\u{301}\u{301}e\u{301}\u{301}\u{301}!"),
      .string("!e\u{301}\u{301}\u{301}e\u{301}\u{301}\u{301}e\u{301}\u{301}\u{301}w")),
    // Go normalization does not decompose this ligature.
    Unary(.string("baﬄe"), .string("eﬄab")),
    Unary(.string("😸😾"), .string("😾😸")),
    Unary(.unknown(.string), unknownString),
    Unary(.dynamic, unknownString),
  ])
func reverse(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.reverse(test.input)
  }
}

private func unknownLength(atLeast minimum: Int) -> CtyValue {
  CtyValue.unknown(.number).refined {
    $0.excludeNull()
    $0.limitNumber(from: .inclusive(.number(minimum)))
  }
}

private let threeAccents = "e\u{301}\u{301}\u{301}"

@Test(
  "TestStrlen",
  arguments: [
    Unary(.string("hello"), .number(5)),
    Unary(.string(""), .number(0)),
    Unary(.string("1"), .number(1)),
    Unary(.string("Живой Журнал"), .number(12)),
    Unary(.string("noe\u{308}l"), .number(4)),
    Unary(.string("w\(threeAccents)\(threeAccents)\(threeAccents)!"), .number(5)),
    Unary(.string("baﬄe"), .number(4)),
    Unary(.string("😸😾"), .number(2)),
    Unary(.unknown(.string), unknownLength(atLeast: 0)),
    Unary(
      CtyValue.unknown(.string).refined {
        $0.requirePrefix("w\(threeAccents)\(threeAccents)\(threeAccents)-")
      },
      unknownLength(atLeast: 5)),
    Unary(.dynamic, unknownLength(atLeast: 0)),
  ])
func strlen(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.stringLength(test.input)
  }
}

private struct SubstrCase: Sendable {
  let input: String
  let offset: Int
  let length: Int
  let want: String

  init(_ input: String, _ offset: Int, _ length: Int, _ want: String) {
    self.input = input
    self.offset = offset
    self.length = length
    self.want = want
  }
}

private let substrCases = namedCases(
  "TestSubstr/",
  [
    SubstrCase("hello", 0, 2, "he"),
    SubstrCase("hello", 1, 3, "ell"),
    SubstrCase("hello", 1, -1, "ello"),
    // Not documented, but <0 is the same as -1.
    SubstrCase("hello", 1, -10, "ello"),
    SubstrCase("hello", 1, 10, "ello"),
    SubstrCase("hello", -3, -1, "llo"),
    SubstrCase("hello", -3, 2, "ll"),
    SubstrCase("hello", 10, 10, ""),
    SubstrCase("hello", 0, 0, ""),
    SubstrCase("noe\u{308}l", 0, 3, "noe\u{308}"),
    SubstrCase("noe\u{308}l", 3, -1, "l"),
    SubstrCase(
      "w\(threeAccents)\(threeAccents)\(threeAccents)!", 2, 2, threeAccents + threeAccents),
    SubstrCase("w\(threeAccents)\(threeAccents)\(threeAccents)!", 3, 2, threeAccents + "!"),
    SubstrCase("w\(threeAccents)\(threeAccents)\(threeAccents)!", -2, -1, threeAccents + "!"),
    SubstrCase("noe\u{308}l", -2, -1, "e\u{308}l"),
    SubstrCase("😸😾", 0, 1, "😸"),
    SubstrCase("😸😾", 1, 1, "😾"),
  ]
) { CtyValue.string($0.input).debugDescription }

@Test("TestSubstr", arguments: substrCases)
private func substr(_ named: NamedCase<SubstrCase>) {
  let test = named.test
  expectResult(.string(test.want)) {
    try CtyFunction.substring(.string(test.input), .number(test.offset), .number(test.length))
  }
}

private struct JoinCase: Sendable, CustomTestStringConvertible {
  let name: String
  let separator: CtyValue
  let lists: [CtyValue]
  let want: CtyValue

  var testDescription: String { name }
}

private let helloWorld = try! CtyValue.list([.string("hello"), .string("world")])

@Test(
  "TestJoin",
  arguments: try [
    JoinCase(
      name: "single two-element list", separator: .string("-"), lists: [helloWorld],
      want: .string("hello-world")),
    JoinCase(
      name: "multiple single-element lists", separator: .string("-"),
      lists: [.list([.string("chicken")]), .list([.string("egg")])],
      want: .string("chicken-egg")),
    JoinCase(
      name: "single single-element list", separator: .string("-"),
      lists: [.list([.string("chicken")])], want: .string("chicken")),
    JoinCase(
      name: "blank separator", separator: .string(""),
      lists: [.list([.string("horse"), .string("face")])], want: .string("horseface")),
    JoinCase(
      name: "marked list", separator: .string("-"), lists: [helloWorld.marked("sensitive")],
      want: CtyValue.string("hello-world").marked("sensitive")),
    JoinCase(
      name: "marked separator", separator: CtyValue.string("-").marked("sensitive"),
      lists: [helloWorld], want: CtyValue.string("hello-world").marked("sensitive")),
    JoinCase(
      name: "list with some marked elements", separator: .string("-"),
      lists: [.list([CtyValue.string("hello").marked("sensitive"), .string("world")])],
      want: CtyValue.string("hello-world").marked("sensitive")),
    JoinCase(
      name: "multiple marks", separator: CtyValue.string("-").marked("a"),
      lists: [.list([CtyValue.string("hello").marked("b"), CtyValue.string("world").marked("c")])],
      want: CtyValue.string("hello-world").withMarks(CtyValueMarks("a", "b", "c"))),
  ])
private func join(_ test: JoinCase) {
  expectResult(test.want) {
    try CtyFunction.join.call([test.separator] + test.lists)
  }
}

@Test(
  "TestSort",
  arguments: try [
    Unary(.emptyList(of: .string), .emptyList(of: .string)),
    Unary(.list([.string("a")]), .list([.string("a")])),
    Unary(.list([.string("b"), .string("a")]), .list([.string("a"), .string("b")])),
    Unary(
      .list([.string("b"), .string("a"), .string("c")]),
      .list([.string("a"), .string("b"), .string("c")])),
    Unary(.unknown(.list(.string)), CtyValue.unknown(.list(.string)).refinedAsNotNull()),
    // If the list contains any unknown values then we can still preserve
    // the length of the list by generating a known list with unknown
    // elements, because sort can never change the length.
    Unary(
      .list([.string("b"), .unknown(.string)]),
      .list([.unknown(.string), .unknown(.string)])),
    // For a completely unknown list we can still preserve any refinements
    // it had for its length, because sorting can never change the length.
    Unary(
      CtyValue.unknown(.list(.string)).refined {
        $0.limitLength(to: 1...)
        $0.limitLength(to: ...2)
      },
      CtyValue.unknown(.list(.string)).refined {
        $0.excludeNull()
        $0.limitLength(to: 1...)
        $0.limitLength(to: ...2)
      }),
  ])
func sort(_ test: Unary) {
  expectResult(test.want) {
    try CtyFunction.sort(test.input)
  }
}
