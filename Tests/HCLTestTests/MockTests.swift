// The mock expressions are Equatable, and the tests compare attributes and
// block headers.

import Cty
import HCL
import HCLTest
import TestSupport
import Testing

// MARK: - Comparison helpers

extension Equatable {
  fileprivate func isEqual(to other: Any) -> Bool {
    (other as? Self) == self
  }
}

/// Whether two expressions are equal mock expressions.
private func sameExpression(_ a: any HCLExpression, _ b: any HCLExpression) -> Bool {
  guard let a = a as? any Equatable else { return false }
  return a.isEqual(to: b)
}

private func sameExpressions(_ a: [any HCLExpression]?, _ b: [any HCLExpression]?) -> Bool {
  switch (a, b) {
  case (nil, nil): return true
  case (let a?, let b?):
    return a.count == b.count && zip(a, b).allSatisfy { sameExpression($0, $1) }
  default: return false
  }
}

private func samePairs(_ a: [HCLKeyValuePair]?, _ b: [HCLKeyValuePair]?) -> Bool {
  switch (a, b) {
  case (nil, nil): return true
  case (let a?, let b?):
    return a.count == b.count
      && zip(a, b).allSatisfy {
        sameExpression($0.key, $1.key) && sameExpression($0.value, $1.value)
      }
  default: return false
  }
}

private func sameAttributes(_ a: [String: HCLAttribute], _ b: [String: HCLAttribute]) -> Bool {
  guard Set(a.keys) == Set(b.keys) else { return false }
  return a.allSatisfy { name, attribute in
    let other = b[name]!
    return attribute.name == other.name && attribute.range == other.range
      && attribute.nameRange == other.nameRange
      && sameExpression(attribute.expression, other.expression)
  }
}

private func sameBlocks(_ a: [HCLBlock], _ b: [HCLBlock]) -> Bool {
  a.count == b.count
    && zip(a, b).allSatisfy {
      $0.type == $1.type && $0.labels == $1.labels && $0.definitionRange == $1.definitionRange
        && $0.typeRange == $1.typeRange && $0.labelRanges == $1.labelRanges
    }
}

private func sameContent(_ a: HCLBodyContent, _ b: HCLBodyContent) -> Bool {
  sameAttributes(a.attributes, b.attributes) && sameBlocks(a.blocks, b.blocks)
    && a.missingItemRange == b.missingItemRange
}

private func block(_ type: String, _ labels: [String] = []) -> HCLBlock {
  HCLBlock(type: type, labels: labels, body: HCLMergedBody([]))
}

// MARK: - TestMockBodyPartialContent

private struct PartialContentCase: Sendable, CustomTestStringConvertible {
  var name: String
  var input: HCLBodyContent
  var schema: HCLBodySchema
  var want: HCLBodyContent
  var remain: HCLBodyContent
  var diagnosticCount: Int
  var testDescription: String { name }
}

private let partialContentCases: [PartialContentCase] = [
  PartialContentCase(
    name: "empty",
    input: HCLBodyContent(),
    schema: HCLBodySchema(),
    want: HCLBodyContent(),
    remain: HCLBodyContent(),
    diagnosticCount: 0
  ),
  PartialContentCase(
    name: "attribute requested",
    input: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "name": HCLMockLiteralExpression(.string("Ermintrude"))
      ])),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "name")]),
    want: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "name": HCLMockLiteralExpression(.string("Ermintrude"))
      ])),
    remain: HCLBodyContent(),
    diagnosticCount: 0
  ),
  PartialContentCase(
    name: "attribute remains",
    input: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "name": HCLMockLiteralExpression(.string("Ermintrude"))
      ])),
    schema: HCLBodySchema(),
    want: HCLBodyContent(),
    remain: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "name": HCLMockLiteralExpression(.string("Ermintrude"))
      ])),
    diagnosticCount: 0
  ),
  PartialContentCase(
    name: "attribute missing",
    input: HCLBodyContent(),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "name", isRequired: true)]),
    want: HCLBodyContent(),
    remain: HCLBodyContent(),
    diagnosticCount: 1  // missing attribute "name"
  ),
  PartialContentCase(
    name: "block requested, no labels",
    input: HCLBodyContent(blocks: [block("baz")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "baz")]),
    want: HCLBodyContent(blocks: [block("baz")]),
    remain: HCLBodyContent(),
    diagnosticCount: 0
  ),
  PartialContentCase(
    name: "block requested, wrong labels",
    input: HCLBodyContent(blocks: [block("baz")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "baz", labelNames: ["foo"])]),
    // As in the native syntax, a block with the wrong labels is in neither
    // the content nor the remaining body.
    want: HCLBodyContent(),
    remain: HCLBodyContent(),
    diagnosticCount: 1  // "baz" requires 1 label
  ),
  PartialContentCase(
    name: "block remains",
    input: HCLBodyContent(blocks: [block("baz")]),
    schema: HCLBodySchema(),
    want: HCLBodyContent(),
    remain: HCLBodyContent(blocks: [block("baz")]),
    diagnosticCount: 0
  ),
  PartialContentCase(
    name: "various",
    input: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "name": HCLMockLiteralExpression(.string("Ermintrude")),
        "age": HCLMockLiteralExpression(.number(32)),
      ]),
      blocks: [block("baz"), block("bar", ["foo1"]), block("bar", ["foo2"])]
    ),
    schema: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "name")],
      blocks: [HCLBlockHeaderSchema(type: "bar", labelNames: ["name"])]
    ),
    want: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "name": HCLMockLiteralExpression(.string("Ermintrude"))
      ]),
      blocks: [block("bar", ["foo1"]), block("bar", ["foo2"])]
    ),
    remain: HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: ["age": HCLMockLiteralExpression(.number(32))]),
      blocks: [block("baz")]
    ),
    diagnosticCount: 0
  ),
]

@Test("TestMockBodyPartialContent", arguments: partialContentCases)
private func mockBodyPartialContent(_ test: PartialContentCase) throws {
  let body = HCLMockBody(test.input)
  let (partial, diagnostics) = body.partialContent(matching: test.schema).pair
  let got = partial.content
  let remainBody = partial.remainder
  #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
  #expect(sameContent(got, test.want), "wrong result: \(got)")
  let remain = try #require(remainBody as? HCLMockBody)
  #expect(sameContent(remain.bodyContent, test.remain), "wrong remain: \(remain.bodyContent)")
}

// MARK: - TestExprList

private struct ExpressionListCase: Sendable, CustomTestStringConvertible {
  var name: String
  var input: any HCLExpression
  var want: [any HCLExpression]?
  var diagnostics: String?
  var testDescription: String { name }
}

private let expressionListCases: [ExpressionListCase] = try! [
  ExpressionListCase(
    name: "as list",
    input: HCLMockLiteralExpression(.list([.string("foo"), .string("bar")])),
    want: [HCLMockLiteralExpression(.string("foo")), HCLMockLiteralExpression(.string("bar"))]
  ),
  ExpressionListCase(
    name: "as tuple",
    input: HCLMockLiteralExpression(.tuple([.string("foo"), .string("bar")])),
    want: [HCLMockLiteralExpression(.string("foo")), HCLMockLiteralExpression(.string("bar"))]
  ),
  ExpressionListCase(
    name: "not list",
    input: HCLMockLiteralExpression(.object(["a": .string("foo"), "b": .string("bar")])),
    want: nil,
    diagnostics: "list expression is required"
  ),
]

@Test("TestExprList", arguments: expressionListCases)
private func expressionList(_ test: ExpressionListCase) {
  let (got, diagnostics) = result(try test.input.requireStaticElements())
  if let want = test.diagnostics {
    #expect(diagnostics.hasErrors)
    #expect(diagnostics.contains { $0.detail.contains(want) }, "\(diagnostics)")
  } else {
    #expect(!diagnostics.hasErrors, "\(diagnostics)")
  }
  #expect(sameExpressions(got, test.want), "incorrect expression: \(String(describing: got))")
}

// MARK: - TestExprMap

private struct ExpressionMapCase: Sendable, CustomTestStringConvertible {
  var name: String
  var input: any HCLExpression
  var want: [HCLKeyValuePair]?
  var diagnostics: String?
  var testDescription: String { name }
}

private func pair(_ key: CtyValue, _ value: CtyValue) -> HCLKeyValuePair {
  HCLKeyValuePair(key: HCLMockLiteralExpression(key), value: HCLMockLiteralExpression(value))
}

private let expressionMapCases: [ExpressionMapCase] = try! [
  ExpressionMapCase(
    name: "as object",
    input: HCLMockLiteralExpression(.object(["name": .string("test"), "count": .number(2)])),
    want: [pair(.string("count"), .number(2)), pair(.string("name"), .string("test"))]
  ),
  ExpressionMapCase(
    name: "as map",
    input: HCLMockLiteralExpression(.map(["name": .string("test"), "version": .string("2.0.0")])),
    want: [pair(.string("name"), .string("test")), pair(.string("version"), .string("2.0.0"))]
  ),
  ExpressionMapCase(
    name: "not map",
    input: HCLMockLiteralExpression(.list([.string("foo"), .string("bar")])),
    want: nil,
    diagnostics: "map expression is required"
  ),
]

@Test("TestExprMap", arguments: expressionMapCases)
private func expressionMap(_ test: ExpressionMapCase) {
  let (got, diagnostics) = result(try test.input.requireStaticPairs())
  if let want = test.diagnostics {
    #expect(diagnostics.hasErrors)
    #expect(diagnostics.contains { $0.detail.contains(want) }, "\(diagnostics)")
  } else {
    #expect(!diagnostics.hasErrors, "\(diagnostics)")
  }
  #expect(samePairs(got, test.want), "incorrect expression: \(String(describing: got))")
}
