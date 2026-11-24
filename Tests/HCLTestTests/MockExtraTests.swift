// More tests of the hcltest mocks. The expected values were checked
// against Go HCL at the pinned version, except for the diagnostics of the
// content methods, which are those of the native syntax.

import Cty
import HCL
import HCLTest
import TestSupport
import Testing

@Test func mockBodyContentReportsExtraneousItems() {
  let body = HCLMockBody(
    HCLBodyContent(
      attributes: [String: HCLAttribute](mocking: [
        "b": HCLMockLiteralExpression(.bool(true)),
        "a": HCLMockLiteralExpression(.bool(false)),
      ]),
      blocks: [
        HCLBlock(type: "thing", body: HCLMergedBody([]), typeRange: HCLRange(filename: "type"))
      ]
    ))
  let (content, diagnostics) = body.content(matching: HCLBodySchema()).pair
  #expect(content.attributes.isEmpty)
  #expect(content.blocks.isEmpty)
  #expect(
    diagnostics.map(\.description) == [
      "MockAttrs: Unsupported argument; An argument named \"a\" is not expected here.",
      "MockAttrs: Unsupported argument; An argument named \"b\" is not expected here.",
      "type: Unsupported block type; Blocks of type \"thing\" are not expected here.",
    ])
}

@Test func mockBodyPartialContentDiagnostics() {
  let missing = HCLRange(filename: "missing")
  let body = HCLMockBody(
    HCLBodyContent(
      blocks: [
        HCLBlock(type: "baz", body: HCLMergedBody([]), openBraceRange: HCLRange(filename: "brace"))
      ], missingItemRange: missing))
  let (partial, diagnostics) = body.partialContent(
    matching: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "name", isRequired: true)],
      blocks: [HCLBlockHeaderSchema(type: "baz", labelNames: ["a", "b"])]
    )
  ).pair
  let content = partial.content
  let remain = partial.remainder
  #expect(content.blocks.isEmpty)
  #expect(content.missingItemRange == missing)
  #expect(remain.missingItemRange == missing)
  #expect(
    diagnostics.map(\.description) == [
      "missing: Missing required argument; The argument \"name\" is required, but no definition was found.",
      "brace: Missing a for baz; All baz blocks must have 2 labels (a, b).",
    ])
}

@Test func mockBodyJustAttributes() throws {
  let attributes = [String: HCLAttribute](mocking: ["a": HCLMockLiteralExpression(.number(1))])
  let (got, diagnostics) = HCLMockBody(HCLBodyContent(attributes: attributes)).attributesOnly().pair
  #expect(diagnostics.isEmpty)
  #expect(Array(got.keys) == ["a"])
  let attribute = try #require(got["a"])
  #expect(attribute.range == HCLRange(filename: "MockAttrs"))
  #expect(attribute.nameRange == HCLRange(filename: "MockAttrs"))
  #expect(attribute.expression as? HCLMockLiteralExpression == HCLMockLiteralExpression(.number(1)))

  let withBlocks = HCLMockBody(
    HCLBodyContent(
      attributes: attributes,
      blocks: [
        HCLBlock(type: "b", body: HCLMergedBody([]), typeRange: HCLRange(filename: "b")),
        HCLBlock(type: "c", body: HCLMergedBody([]), typeRange: HCLRange(filename: "c")),
      ],
      missingItemRange: HCLRange(filename: "missing")))
  let (blocked, blockDiagnostics) = withBlocks.attributesOnly().pair
  #expect(blocked.count == 1)
  #expect(
    blockDiagnostics.map(\.description) == [
      "b: Unexpected \"b\" block; Blocks are not allowed here."
    ])
}

@Test func mockLiteralExpression() throws {
  let expression = HCLMockLiteralExpression(.string("x"))
  let (value, diagnostics) = expression.evaluate().pair
  #expect(value == .string("x"))
  #expect(diagnostics.isEmpty)
  #expect(expression.variables.isEmpty)
  #expect(expression.range == HCLRange(filename: "MockExprLiteral"))
  #expect(expression.startRange == expression.range)
  // Not static lists or maps: unknown, null and set values.
  #expect(HCLMockLiteralExpression(.unknown(.list(.string))).staticElements == nil)
  #expect(HCLMockLiteralExpression(.null(.list(.string))).staticElements == nil)
  #expect(try HCLMockLiteralExpression(.set([.string("a")])).staticElements == nil)
  #expect(HCLMockLiteralExpression(.unknown(.map(.string))).staticPairs == nil)
  #expect(HCLMockLiteralExpression(.null(.map(.string))).staticPairs == nil)
}

@Test func mockVariableExpression() {
  let expression = HCLMockVariableExpression("foo")
  let range = HCLRange(filename: "MockExprVariable")
  #expect(expression.range == range)
  #expect(expression.startRange == range)
  #expect(expression.variables == [HCLTraversal("foo", range: range)])

  let parent = HCLEvaluationContext(variables: ["foo": .string("bar")])
  let child = parent.makeChild()
  let (value, diagnostics) = expression.evaluate(in: child).pair
  #expect(value == .string("bar"))
  #expect(diagnostics.isEmpty)

  let (undefined, undefinedDiagnostics) = HCLMockVariableExpression("baz").evaluate(in: child).pair
  #expect(undefined == .dynamic)
  #expect(
    undefinedDiagnostics.map(\.description) == [
      "Reference to undefined variable; Variable \"baz\" is not defined."
    ])

  let (traversal, traversalDiagnostics) = result(try expression.requireStaticTraversal())
  #expect(traversal == HCLTraversal("foo", range: range))
  #expect(traversalDiagnostics.isEmpty)
  #expect(expression.staticKeyword == "foo")
}

@Test func mockTraversalExpression() {
  let expression = HCLMockTraversalExpression(source: "foo.bar")
  #expect(expression.traversal.rootName == "foo")
  #expect(expression.traversal.path.count == 1)
  #expect(
    expression.range
      == HCLRange(
        filename: "MockExprTraversal", start: .initial,
        end: HCLPosition(line: 1, column: 8, byte: 7)))
  #expect(expression.startRange == expression.range)
  #expect(expression.variables == [expression.traversal])

  let context = HCLEvaluationContext(variables: ["foo": .object(["bar": .number(3)])])
  let (value, diagnostics) = expression.evaluate(in: context).pair
  #expect(value == .number(3))
  #expect(diagnostics.isEmpty)

  let (traversal, traversalDiagnostics) = result(try expression.requireStaticTraversal())
  #expect(traversal == expression.traversal)
  #expect(traversalDiagnostics.isEmpty)
  let (relative, relativeDiagnostics) = result(try expression.requireStaticRelativeTraversal())
  // The root becomes an attribute step.
  #expect(
    relative == [
      .attribute("foo", range: expression.traversal.rootRange),
      expression.traversal.path[0],
    ])
  #expect(relativeDiagnostics.isEmpty)
}

@Test func mockListExpressionOfDifferentTypes() {
  let list = HCLMockListExpression([
    HCLMockLiteralExpression(.string("a")), HCLMockLiteralExpression(.number(1)),
  ])
  let (value, diagnostics) = list.evaluate().pair
  #expect(value == .dynamic)
  #expect(diagnostics.count == 1)
  #expect(diagnostics.first?.severity == .error)
  #expect(diagnostics.first?.summary == "Invalid list elements")
  #expect(
    diagnostics.first?.detail == "inconsistent list element types (string then number)")
}

@Test func mockListExpression() throws {
  let empty = HCLMockListExpression([])
  #expect(empty.evaluate().value == .emptyList(of: .dynamic))
  #expect(empty.range == HCLRange(filename: "MockExprList"))
  #expect(empty.startRange == empty.range)

  let list = HCLMockListExpression([
    HCLMockLiteralExpression(.string("a")), HCLMockVariableExpression("b"),
  ])
  let (value, diagnostics) = list.evaluate(in: HCLEvaluationContext(variables: ["b": .string("c")]))
    .pair
  #expect(try value == .list([.string("a"), .string("c")]))
  #expect(diagnostics.isEmpty)
  #expect(list.variables.map(\.rootName) == ["b"])

  let (elements, listDiagnostics) = result(try list.requireStaticElements())
  #expect(elements?.count == 2)
  #expect(elements?.first as? HCLMockLiteralExpression == HCLMockLiteralExpression(.string("a")))
  #expect(listDiagnostics.isEmpty)
}
