import Cty
import HCL
import HCLWrite
import Testing

struct ValueCase: Sendable, CustomTestStringConvertible {
  var id: String
  var val: CtyValue
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct TupleCase: Sendable, CustomTestStringConvertible {
  var id: String
  var val: [[TokenFixture]]
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct ObjectCase: Sendable, CustomTestStringConvertible {
  var id: String
  var val: [(name: [TokenFixture], value: [TokenFixture])]
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct FunctionCallCase: Sendable, CustomTestStringConvertible {
  var id: String
  var funcName: String
  var val: [[TokenFixture]]
  var want: [TokenFixture]
  var testDescription: String { id }
}

private let consistencyTupleCases: [(name: String, elements: [CtyValue])] = [
  ("no elements", []),
  ("one element", [.string("hello")]),
  ("two elements", [.string("hello"), .string("world")]),
]

private let consistencyObjectCases: [(name: String, attributes: [String: CtyValue])] = [
  ("no elements", [:]),
  ("one element", ["greeting": .string("hello")]),
  ("two elements", ["greeting1": .string("hello"), "greeting2": .string("world")]),
]

@Suite struct HCLWriteGenerateTests {
  @Test("TestTokensForValue", arguments: tokensForValueCases)
  func tokensForValue(_ test: ValueCase) throws {
    #expect(try describe(HCLWrite.TokenSequence(literal: test.val)) == describe(test.want))
  }

  @Test("TestTokensForTraversal")
  func tokensForTraversal() {
    let traversal: HCLTraversal = HCLTraversal(
      "root", path: [.attribute("attr"), .index(.string("index"))])
    let want = [
      tok(.identifier, "root", 0), tok(.dot, ".", 0), tok(.identifier, "attr", 0),
      tok(.openBracket, "[", 0), tok(.openQuote, "\"", 0), tok(.quotedLiteral, "index", 0),
      tok(.closeQuote, "\"", 0), tok(.closeBracket, "]", 0),
    ]
    #expect(describe(HCLWrite.TokenSequence(traversal)) == describe(want))
  }

  @Test("TestTokensForTuple", arguments: tokensForTupleCases)
  func tokensForTuple(_ test: TupleCase) {
    #expect(
      describe(HCLWrite.TokenSequence.tuple(test.val.map(tokens))) == describe(test.want))
  }

  @Test("TestTokensForObject", arguments: tokensForObjectCases)
  func tokensForObject(_ test: ObjectCase) {
    let attributes = test.val.map {
      (name: tokens($0.name), value: tokens($0.value))
    }
    #expect(describe(HCLWrite.TokenSequence.object(attributes)) == describe(test.want))
  }

  @Test("TestTokensForFunctionCall", arguments: tokensForFunctionCallCases)
  func tokensForFunctionCall(_ test: FunctionCallCase) {
    let got = HCLWrite.TokenSequence.call(
      test.funcName, arguments: test.val.map(tokens))
    #expect(describe(got) == describe(test.want))
  }

  @Test("TestTokenGenerateConsistency/tuple_constructor", arguments: consistencyTupleCases)
  func tupleConsistency(_ test: (name: String, elements: [CtyValue])) throws {
    let list: CtyValue =
      try test.elements.isEmpty ? .emptyList(of: .dynamic) : .list(test.elements)
    let fromListValue = try HCLWrite.TokenSequence(literal: list)
    let fromTupleValue = try HCLWrite.TokenSequence(literal: .tuple(test.elements))
    let fromTupleTokens = try HCLWrite.TokenSequence.tuple(
      test.elements.map { try .init(literal: $0) })
    #expect(describe(fromListValue) == describe(fromTupleTokens))
    #expect(describe(fromTupleValue) == describe(fromTupleTokens))
  }

  @Test("TestTokenGenerateConsistency/object_constructor", arguments: consistencyObjectCases)
  func objectConsistency(_ test: (name: String, attributes: [String: CtyValue])) throws {
    let map: CtyValue =
      try test.attributes.isEmpty ? .emptyMap(of: .dynamic) : .map(test.attributes)
    let fromMapValue = try HCLWrite.TokenSequence(literal: map)
    let fromObjectValue = try HCLWrite.TokenSequence(literal: .object(test.attributes))
    // The literal writes the attributes in cty's order, which sorts
    // them by name. TokenSequence.object keeps the caller's order, so the
    // attributes must be in that order too.
    let attributes = try test.attributes.sorted { $0.key < $1.key }.map { name, value in
      (
        name: HCLWrite.TokenSequence.identifier(name),
        value: try HCLWrite.TokenSequence(literal: value)
      )
    }
    let fromObjectTokens = HCLWrite.TokenSequence.object(attributes)
    #expect(describe(fromMapValue) == describe(fromObjectTokens))
    #expect(describe(fromObjectValue) == describe(fromObjectTokens))
  }
}
