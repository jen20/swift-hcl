import Cty
import Testing

// Internal declarations used: HCLMergedBody and HCLMergedBody.bodies, because
// the test compares the remaining body with a HCLMergedBody value.
@testable import HCL

/// A body that has the named attributes and the counted blocks.
private struct Victim: HCLBody, Equatable {
  var name = ""
  var hasAttributes: [String] = []
  var hasBlocks: [String: Int]?
  var diagnosticCount = 0

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    partialContent(matching: schema).map(\.content)
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    var remain = Victim(name: name)
    let names = Set(hasAttributes)
    for attributeName in hasAttributes
    where !schema.attributes.contains(where: { $0.name == attributeName }) {
      remain.hasAttributes.append(attributeName)
    }

    var attributes: [String: HCLAttribute] = [:]
    var blocks: [HCLBlock] = []
    let range = HCLRange(filename: name)
    for attributeSchema in schema.attributes where names.contains(attributeSchema.name) {
      attributes[attributeSchema.name] = HCLAttribute(
        name: attributeSchema.name, expression: TestExpression(), nameRange: range)
    }

    if let hasBlocks {
      for blockSchema in schema.blocks {
        for _ in 0..<(hasBlocks[blockSchema.type] ?? 0) {
          blocks.append(
            HCLBlock(type: blockSchema.type, body: HCLMergedBody([]), definitionRange: range))
        }
      }
      remain.hasBlocks = hasBlocks.filter { type, _ in
        !schema.blocks.contains(where: { $0.type == type })
      }
    }

    let content = HCLBodyContent(attributes: attributes, blocks: blocks)
    return HCLResult(
      HCLPartial(content: content, remainder: remain), diagnostics: fakeDiagnostics(range))
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    let range = HCLRange(filename: name)
    var attributes = [String: HCLAttribute]()
    for attributeName in hasAttributes {
      attributes[attributeName] = HCLAttribute(
        name: attributeName, expression: TestExpression(), nameRange: range)
    }
    return HCLResult(attributes, diagnostics: fakeDiagnostics(range))
  }

  var missingItemRange: HCLRange { HCLRange(filename: name) }

  private func fakeDiagnostics(_ range: HCLRange) -> HCLDiagnostics {
    HCLDiagnostics(
      (0..<diagnosticCount).map { i in
        HCLDiagnostic(
          severity: .error, summary: "Fake diagnostic \(i)", detail: "For testing only.",
          context: range)
      })
  }
}

/// The parts of an attribute that the tests set.
private struct AttributeSummary: Equatable {
  var name: String
  var nameRange: HCLRange
}

/// The parts of a block that the tests set.
private struct BlockSummary: Equatable {
  var type: String
  var definitionRange: HCLRange
}

/// The parts of body content that the tests set, to compare.
private struct ContentSummary: Equatable {
  var attributes: [String: AttributeSummary] = [:]
  var blocks: [BlockSummary] = []

  init(attributes: [String: AttributeSummary] = [:], blocks: [BlockSummary] = []) {
    self.attributes = attributes
    self.blocks = blocks
  }

  init(_ content: HCLBodyContent) {
    attributes = content.attributes.mapValues {
      AttributeSummary(name: $0.name, nameRange: $0.nameRange)
    }
    blocks = content.blocks.map { BlockSummary(type: $0.type, definitionRange: $0.definitionRange) }
  }
}

private func attribute(_ name: String, _ filename: String = "") -> (String, AttributeSummary) {
  (name, AttributeSummary(name: name, nameRange: HCLRange(filename: filename)))
}

private func pizza(_ filename: String = "") -> BlockSummary {
  BlockSummary(type: "pizza", definitionRange: HCLRange(filename: filename))
}

private func schema(_ attributes: [HCLAttributeSchema] = [], blocks: [String] = []) -> HCLBodySchema
{
  HCLBodySchema(attributes: attributes, blocks: blocks.map { HCLBlockHeaderSchema(type: $0) })
}

private let contentCases: [([Victim], HCLBodySchema, ContentSummary, Int)] = [
  ([], schema(), ContentSummary(), 0),
  ([], schema([HCLAttributeSchema(name: "name")]), ContentSummary(), 0),
  ([], schema([HCLAttributeSchema(name: "name", isRequired: true)]), ContentSummary(), 1),
  (
    [Victim(hasAttributes: ["name"])], schema([HCLAttributeSchema(name: "name")]),
    ContentSummary(attributes: Dictionary(uniqueKeysWithValues: [attribute("name")])), 0
  ),
  (
    [
      Victim(name: "first", hasAttributes: ["name"]),
      Victim(name: "second", hasAttributes: ["name"]),
    ],
    schema([HCLAttributeSchema(name: "name")]),
    ContentSummary(attributes: Dictionary(uniqueKeysWithValues: [attribute("name", "first")])), 1
  ),
  (
    [
      Victim(name: "first", hasAttributes: ["name"]),
      Victim(name: "second", hasAttributes: ["age"]),
    ],
    schema([HCLAttributeSchema(name: "name"), HCLAttributeSchema(name: "age")]),
    ContentSummary(
      attributes: Dictionary(
        uniqueKeysWithValues: [attribute("name", "first"), attribute("age", "second")])),
    0
  ),
  ([], schema(blocks: ["pizza"]), ContentSummary(), 0),
  (
    [Victim(hasBlocks: ["pizza": 1])], schema(blocks: ["pizza"]),
    ContentSummary(blocks: [pizza()]), 0
  ),
  (
    [Victim(hasBlocks: ["pizza": 2])], schema(blocks: ["pizza"]),
    ContentSummary(blocks: [pizza(), pizza()]), 0
  ),
  (
    [
      Victim(name: "first", hasBlocks: ["pizza": 1]),
      Victim(name: "second", hasBlocks: ["pizza": 1]),
    ],
    schema(blocks: ["pizza"]), ContentSummary(blocks: [pizza("first"), pizza("second")]), 0
  ),
  (
    [Victim(name: "first"), Victim(name: "second", hasBlocks: ["pizza": 2])],
    schema(blocks: ["pizza"]), ContentSummary(blocks: [pizza("second"), pizza("second")]), 0
  ),
  (
    [Victim(name: "first", hasBlocks: ["pizza": 2]), Victim(name: "second")],
    schema(blocks: ["pizza"]), ContentSummary(blocks: [pizza("first"), pizza("first")]), 0
  ),
  (
    [Victim(name: "first"), Victim(name: "second")], schema(blocks: ["pizza"]), ContentSummary(),
    0
  ),
]

private let partialContentCases: [([Victim], HCLBodySchema, ContentSummary, [Victim], Int)] = [
  ([], schema(), ContentSummary(), [], 0),
  (
    [Victim(name: "first", hasAttributes: ["name", "age"])],
    schema([HCLAttributeSchema(name: "name")]),
    ContentSummary(attributes: Dictionary(uniqueKeysWithValues: [attribute("name", "first")])),
    [Victim(name: "first", hasAttributes: ["age"])], 0
  ),
  (
    [
      Victim(name: "first", hasAttributes: ["name", "age"]),
      Victim(name: "second", hasAttributes: ["name", "pizza"]),
    ],
    schema([HCLAttributeSchema(name: "name")]),
    ContentSummary(attributes: Dictionary(uniqueKeysWithValues: [attribute("name", "first")])),
    [
      Victim(name: "first", hasAttributes: ["age"]),
      Victim(name: "second", hasAttributes: ["pizza"]),
    ],
    1
  ),
  (
    [
      Victim(name: "first", hasAttributes: ["name", "age"]),
      Victim(name: "second", hasAttributes: ["pizza", "soda"]),
    ],
    schema([HCLAttributeSchema(name: "name"), HCLAttributeSchema(name: "soda")]),
    ContentSummary(
      attributes: Dictionary(
        uniqueKeysWithValues: [attribute("name", "first"), attribute("soda", "second")])),
    [
      Victim(name: "first", hasAttributes: ["age"]),
      Victim(name: "second", hasAttributes: ["pizza"]),
    ],
    0
  ),
  (
    [
      Victim(name: "first", hasBlocks: ["pizza": 1]),
      Victim(name: "second", hasBlocks: ["pizza": 1, "soda": 2]),
    ],
    schema(blocks: ["pizza"]),
    ContentSummary(blocks: [pizza("first"), pizza("second")]),
    [Victim(name: "first", hasBlocks: [:]), Victim(name: "second", hasBlocks: ["soda": 2])], 0
  ),
]

private func caseID(_ index: Int) -> String {
  index < 10 ? "0\(index)" : "\(index)"
}

@Suite struct MergedTests {
  @Test("TestHCLMergedBodyContent", arguments: contentCases.indices)
  func mergedBodiesContent(index: Int) {
    let (bodies, schema, want, diagnosticCount) = contentCases[index]
    let merged = HCLMergedBody(bodies)
    let (got, diagnostics) = merged.content(matching: schema).pair
    #expect(diagnostics.count == diagnosticCount, "\(diagnostics)")
    #expect(ContentSummary(got) == want)
  }

  @Test("TestMergeBodiesPartialContent", arguments: partialContentCases.indices)
  func mergeBodiesPartialContent(index: Int) throws {
    let (bodies, schema, wantContent, wantRemain, diagnosticCount) = partialContentCases[index]
    let merged = HCLMergedBody(bodies)
    let (partial, diagnostics) = merged.partialContent(matching: schema).pair
    let got = partial.content
    let remain = partial.remainder
    #expect(diagnostics.count == diagnosticCount, "\(diagnostics)")
    #expect(ContentSummary(got) == wantContent)
    let remainBodies = try #require(remain as? HCLMergedBody).bodies
    #expect(remainBodies.map { $0 as? Victim } == wantRemain.map { $0 })
  }

  // Merged bodies flatten, JustAttributes reports duplicates,
  // and the missing item range comes from the first body.
  @Test func flattensAndMergesAttributes() {
    let inner = HCLMergedBody([Victim(name: "a", hasAttributes: ["x"]), HCLMergedBody([])])
    let merged = HCLMergedBody([inner, Victim(name: "b", hasAttributes: ["x", "y"])])
    let bodies = merged.bodies
    #expect(bodies.map { ($0 as? Victim)?.name } == ["a", "b"])
    #expect(merged.missingItemRange == HCLRange(filename: "a"))
    #expect(HCLMergedBody([]).missingItemRange == HCLRange(filename: "<empty>"))
    #expect(HCLMergedBody([HCLMergedBody([])]).bodies.isEmpty)

    let (attributes, diagnostics) = merged.attributesOnly().pair
    #expect(attributes.keys.sorted() == ["x", "y"])
    #expect(attributes["x"]?.nameRange == HCLRange(filename: "a"))
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Duplicate argument")
    #expect(diagnostics.first?.detail == "Argument \"x\" was already set at a")
    #expect(diagnostics.first?.subject == HCLRange(filename: "b"))
  }

  // A missing required attribute points at the first body.
  @Test func missingRequiredAttribute() {
    let merged = HCLMergedBody(files: [
      HCLFile(body: Victim(name: "a"), bytes: [])
    ])
    let (_, diagnostics) = merged.content(
      matching: schema([HCLAttributeSchema(name: "name", isRequired: true)])
    ).pair
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Missing required argument")
    #expect(
      diagnostics.first?.detail
        == "The argument \"name\" is required, but no definition was found.")
    #expect(diagnostics.first?.subject == HCLRange(filename: "a"))
  }
}
