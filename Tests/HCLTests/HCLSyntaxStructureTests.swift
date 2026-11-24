// Where a test does not need them, the expression of an attribute is a
// placeholder literal and the body of a block is an empty body.

import Cty
import HCL
import Testing

private let placeholder = HCLSyntax.LiteralValueExpression(value: .dynamic)

private func attribute(_ name: String, _ value: CtyValue? = nil) -> HCLSyntax.Attribute {
  HCLSyntax.Attribute(
    name: name, expression: value.map { HCLSyntax.LiteralValueExpression(value: $0) } ?? placeholder
  )
}

private func hclAttribute(_ name: String, _ value: CtyValue? = nil) -> HCLAttribute {
  HCLAttribute(attribute(name, value))
}

private func block(
  _ type: String, labels: [String] = [], labelRanges: [HCLRange] = []
) -> HCLSyntax.Block {
  HCLSyntax.Block(type: type, labels: labels, body: HCLSyntax.Body(), labelRanges: labelRanges)
}

private func hclBlock(_ type: String, labels: [String] = []) -> HCLBlock {
  HCLBlock(block(type, labels: labels))
}

private func body(
  _ attributes: [HCLSyntax.Attribute] = [], _ blocks: [HCLSyntax.Block] = []
) -> HCLSyntax.Body {
  HCLSyntax.Body(
    attributes: Dictionary(uniqueKeysWithValues: attributes.map { ($0.name, $0) }),
    blocks: blocks)
}

private struct BodyContentCase: Sendable {
  var body: HCLSyntax.Body
  var schema: HCLBodySchema
  var partial: Bool
  var want: HCLBodyContent
  var diagnosticCount: Int
}

private let bodyContentCases: [BodyContentCase] = [
  BodyContentCase(
    body: body(), schema: HCLBodySchema(), partial: false, want: HCLBodyContent(),
    diagnosticCount: 0),

  // Attributes
  BodyContentCase(
    body: body([attribute("foo")]),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "foo")]),
    partial: false,
    want: HCLBodyContent(attributes: ["foo": hclAttribute("foo")]),
    diagnosticCount: 0),
  BodyContentCase(
    body: body([attribute("foo")]), schema: HCLBodySchema(), partial: false,
    want: HCLBodyContent(),
    diagnosticCount: 1),  // attribute "foo" is not expected
  BodyContentCase(
    body: body([attribute("foo")]), schema: HCLBodySchema(), partial: true,
    want: HCLBodyContent(),
    diagnosticCount: 0),  // in partial mode, so extra "foo" is acceptable
  BodyContentCase(
    body: body(), schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "foo")]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 0),  // "foo" not required, so no error
  BodyContentCase(
    body: body(),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "foo", isRequired: true)]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 1),  // "foo" is required
  BodyContentCase(
    body: body([attribute("foo")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 1),  // attribute "foo" not expected (it's defined as a block)

  // Blocks
  BodyContentCase(
    body: body([], [block("foo")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: false, want: HCLBodyContent(blocks: [hclBlock("foo")]),
    diagnosticCount: 0),
  BodyContentCase(
    body: body([], [block("foo"), block("foo")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: false, want: HCLBodyContent(blocks: [hclBlock("foo"), hclBlock("foo")]),
    diagnosticCount: 0),
  BodyContentCase(
    body: body([], [block("foo"), block("bar")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: false, want: HCLBodyContent(blocks: [hclBlock("foo")]),
    diagnosticCount: 1),  // blocks of type "bar" not expected
  BodyContentCase(
    body: body([], [block("foo"), block("bar")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: true, want: HCLBodyContent(blocks: [hclBlock("foo")]),
    diagnosticCount: 0),  // extra "bar" allowed because we're in partial mode
  BodyContentCase(
    body: body([], [block("foo", labels: ["bar"])]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo", labelNames: ["name"])]),
    partial: false, want: HCLBodyContent(blocks: [hclBlock("foo", labels: ["bar"])]),
    diagnosticCount: 0),
  BodyContentCase(
    body: body([], [block("foo")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo", labelNames: ["name"])]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 1),  // missing label "name"
  BodyContentCase(
    body: body([], [block("foo", labels: ["bar"], labelRanges: [HCLRange.unknown])]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 1),  // no labels expected
  BodyContentCase(
    body: body(
      [],
      [block("foo", labels: ["bar", "baz"], labelRanges: [HCLRange.unknown, HCLRange.unknown])]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo", labelNames: ["name"])]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 1),  // too many labels
  BodyContentCase(
    body: body([attribute("foo")]),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")]),
    partial: false, want: HCLBodyContent(),
    diagnosticCount: 1),  // should've been a block, not an attribute
]

private struct JustAttributesCase: Sendable {
  var body: HCLSyntax.Body
  var want: [String: HCLAttribute]
  var diagnosticCount: Int
}

/// The remaining body of a partial content for the schema, which hides the
/// names that the schema takes.
private func remain(_ body: HCLSyntax.Body, _ schema: HCLBodySchema) -> HCLSyntax.Body {
  body.partialContent(matching: schema).value.remainder as! HCLSyntax.Body
}

private let justAttributesCases: [JustAttributesCase] = [
  JustAttributesCase(body: HCLSyntax.Body(), want: [:], diagnosticCount: 0),
  JustAttributesCase(body: body(), want: [:], diagnosticCount: 0),
  JustAttributesCase(
    body: body([attribute("foo", .string("bar"))]),
    want: ["foo": hclAttribute("foo", .string("bar"))], diagnosticCount: 0),
  JustAttributesCase(
    body: body([attribute("foo", .string("bar"))], [block("foo")]),
    want: ["foo": hclAttribute("foo", .string("bar"))],
    diagnosticCount: 1),  // blocks are not allowed here
  JustAttributesCase(
    // Simulate a call to PartialContent
    body: remain(
      body([attribute("foo", .string("bar"))]),
      HCLBodySchema(attributes: [HCLAttributeSchema(name: "foo")])),
    want: [:], diagnosticCount: 0),
  JustAttributesCase(
    // Simulate a call to PartialContent
    body: remain(
      body([attribute("foo", .string("bar"))], [block("foo")]),
      HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")])),
    want: ["foo": hclAttribute("foo", .string("bar"))],
    diagnosticCount: 0),  // hiddenBlocks from PartialContent's remain cause block foo to be ignored
]

private func caseID(_ index: Int) -> String {
  index < 10 ? "0\(index)" : "\(index)"
}

@Suite struct HCLSyntaxStructureTests {
  @Test("TestBodyContent", arguments: bodyContentCases.indices)
  func bodyContent(_ index: Int) {
    let test = bodyContentCases[index]
    let (got, diagnostics) =
      (test.partial
      ? test.body.partialContent(matching: test.schema).map(\.content)
      : test.body.content(matching: test.schema)).pair
    #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
    #expect(dumpContent(got) == dumpContent(test.want))
  }

  @Test("TestBodyJustAttributes", arguments: justAttributesCases.indices)
  func attributesOnly(_ index: Int) {
    let test = justAttributesCases[index]
    let (got, diagnostics) = test.body.attributesOnly().pair
    #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
    #expect(dumpAttributes(got) == dumpAttributes(test.want))
  }

  // The texts of the content diagnostics, with suggestions.
  @Test func contentDiagnostics() {
    let body = body(
      [attribute("fob"), attribute("blk")],
      [
        block("thing", labels: ["a", "b"], labelRanges: [HCLRange.unknown, HCLRange.unknown]),
        block("thingy"), block("attr"), block("named", labels: ["x", "y"]),
      ])
    let schema = HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "foo"), HCLAttributeSchema(name: "attr")],
      blocks: [
        HCLBlockHeaderSchema(type: "thing", labelNames: ["n"]),
        HCLBlockHeaderSchema(type: "blk"),
        HCLBlockHeaderSchema(type: "named", labelNames: ["a", "b", "c"]),
      ])
    let (_, diagnostics) = body.content(matching: schema).pair
    #expect(
      diagnostics.map(\.summary) == [
        "Extraneous label for thing", "Missing c for named", "Unsupported argument",
        "Unsupported argument", "Unsupported block type", "Unsupported block type",
      ])
    #expect(
      diagnostics.map(\.detail) == [
        "Only 1 labels (n) are expected for thing blocks.",
        "All named blocks must have 3 labels (a, b, c).",
        "An argument named \"blk\" is not expected here. Did you mean to define a block of type \"blk\"?",
        "An argument named \"fob\" is not expected here. Did you mean \"foo\"?",
        "Blocks of type \"thingy\" are not expected here. Did you mean \"thing\"?",
        "Blocks of type \"attr\" are not expected here. Did you mean to define argument \"attr\"? If so, use the equals sign to assign it a value.",
      ])
  }
}

@Test("Names match a schema by their Unicode scalars, as in Go HCL")
func contentMatchesNamesByScalars() {
  // In Go HCL, an attribute and a block type in NFD do not match schema
  // names in NFC, though Swift String == finds them equal.
  let schema = HCLBodySchema(
    attributes: [HCLAttributeSchema(name: "\u{E9}")],
    blocks: [HCLBlockHeaderSchema(type: "b\u{E9}")])
  let (nfd, _) = HCLSyntax.parseConfiguration(
    Array("e\u{301} = 1\nbe\u{301} {}\n".utf8), filename: "a.hcl"
  ).pair
  let (content, diagnostics) = nfd.body.content(matching: schema).pair
  #expect(content.attributes.isEmpty)
  #expect(content.blocks.isEmpty)
  #expect(diagnostics.map(\.summary) == ["Unsupported argument", "Unsupported block type"])
  let (nfc, _) = HCLSyntax.parseConfiguration(
    Array("\u{E9} = 1\nb\u{E9} {}\n".utf8), filename: "a.hcl"
  ).pair
  let (nfcContent, nfcDiagnostics) = nfc.body.content(matching: schema).pair
  #expect(nfcContent.attributes.count == 1)
  #expect(nfcContent.blocks.count == 1)
  #expect(nfcDiagnostics.isEmpty)
}
