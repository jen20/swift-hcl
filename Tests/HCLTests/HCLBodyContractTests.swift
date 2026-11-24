// The contract that every body syntax keeps when it matches a schema. Each
// case is the same body in the native syntax and in JSON, and the suite
// runs it against both. Where the two syntaxes behave differently, the case
// gives a separate expectation for each.
//
// The suite also runs each case against a mock body that holds the content
// of the native body, against a merged body of the native body alone, and
// against the native body with its dynamic blocks expanded. Each expects
// the same results as the native syntax.
//
// A diagnostic is its summary and the text of its subject range. The file
// name of every range is "test".

import HCL
import HCLExtensions
import HCLTest
import Testing

/// A syntax that the suite runs each case against.
enum BodySyntax: String, CaseIterable, Sendable {
  case native
  case json
  case mock
  case merged
  case dynamic

  /// The body of the source for the syntax. A mock body has the content
  /// of the native body, a merged body has the native body alone, and a
  /// dynamic body expands the native body. The source of each is in the
  /// native syntax.
  func parse(_ source: PerSyntax<String>) -> any HCLBody {
    switch self {
    case .native, .json: return parseFile(source[self]).body
    case .merged: return HCLMergedBody([parseFile(source.native).body])
    case .dynamic: return parseFile(source.native).body.expandingDynamicBlocks()
    case .mock:
      // swift-format-ignore: NeverForceUnwrap
      let body = parseFile(source.native).body as! HCLSyntax.Body
      return HCLMockBody(
        HCLBodyContent(
          attributes: body.attributes.mapValues { HCLAttribute($0) },
          blocks: body.blocks.map { HCLBlock($0) },
          missingItemRange: body.missingItemRange))
    }
  }

  private func parseFile(_ source: String) -> HCLFile {
    let bytes = Array(source.utf8)
    let result =
      switch self {
      case .native, .mock, .merged, .dynamic: HCLSyntax.parseConfiguration(bytes, filename: "test")
      case .json: HCLJSON.parseConfiguration(bytes, filename: "test")
      }
    #expect(result.diagnostics.isEmpty, "the source of a case must parse")
    return result.value
  }
}

/// A value that is the same for both syntaxes, or that differs between
/// them.
struct PerSyntax<Value: Sendable>: Sendable {
  var native: Value
  var json: Value

  subscript(syntax: BodySyntax) -> Value {
    switch syntax {
    case .native, .mock, .merged, .dynamic: native
    case .json: json
    }
  }
}

extension PerSyntax: ExpressibleByArrayLiteral where Value: RangeReplaceableCollection {
  /// The same collection for both syntaxes.
  init(arrayLiteral elements: Value.Element...) {
    self.init(native: Value(elements), json: Value(elements))
  }
}

/// The parts of a diagnostic that the contract checks.
struct ContractDiagnostic: Equatable, Sendable, CustomStringConvertible {
  var summary: String
  var subject: String

  init(_ summary: String, _ subject: String) {
    self.summary = summary
    self.subject = subject
  }

  init(_ diagnostic: HCLDiagnostic) {
    self.init(diagnostic.summary, diagnostic.subject?.description ?? "")
  }

  var description: String { "\(summary) @ \(subject)" }
}

struct BodyContractCase: Sendable, CustomTestStringConvertible {
  var id: String
  var source: PerSyntax<String>
  var schema: HCLBodySchema

  /// The names of the attributes in the content, sorted.
  var attributes: PerSyntax<[String]> = []

  /// Each block in the content as its type and labels, with spaces.
  var blocks: PerSyntax<[String]> = []

  /// The diagnostics of `content`.
  var content: PerSyntax<[ContractDiagnostic]> = []

  /// The diagnostics of `partialContent`.
  var partial: PerSyntax<[ContractDiagnostic]> = []

  /// The diagnostics of `content` with an empty schema on the remaining
  /// body of `partialContent`: the items that the schema left over.
  var leftover: PerSyntax<[ContractDiagnostic]> = []

  var testDescription: String { id }
}

private func names(_ content: HCLBodyContent) -> (attributes: [String], blocks: [String]) {
  (
    content.attributes.keys.sorted(),
    content.blocks.map { ([$0.type] + $0.labels).joined(separator: " ") }
  )
}

private func contract(_ diagnostics: HCLDiagnostics) -> [ContractDiagnostic] {
  diagnostics.map(ContractDiagnostic.init)
}

private let missingRequired = HCLBodySchema(attributes: [
  HCLAttributeSchema(name: "a", isRequired: true)
])

private let bodyContractCases: [BodyContractCase] = [
  BodyContractCase(
    id: "missing required attribute",
    source: PerSyntax(native: "", json: "{}"),
    schema: missingRequired,
    content: PerSyntax(
      native: [ContractDiagnostic("Missing required argument", "test:1,1-1")],
      json: [ContractDiagnostic("Missing required argument", "test:1,2-3")]),
    partial: PerSyntax(
      native: [ContractDiagnostic("Missing required argument", "test:1,1-1")],
      json: [ContractDiagnostic("Missing required argument", "test:1,2-3")])),

  BodyContractCase(
    id: "present required attribute",
    source: PerSyntax(native: "a = 1\n", json: #"{"a": 1}"#),
    schema: missingRequired,
    attributes: ["a"]),

  // An attribute that the schema does not name is an error for content.
  // Partial content leaves it in the remaining body.
  BodyContractCase(
    id: "leftover attribute",
    source: PerSyntax(native: "a = 1\nb = 2\n", json: #"{"a": 1, "b": 2}"#),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "a")]),
    attributes: ["a"],
    content: PerSyntax(
      native: [ContractDiagnostic("Unsupported argument", "test:2,1-2")],
      json: [ContractDiagnostic("Extraneous JSON object property", "test:1,10-13")]),
    leftover: PerSyntax(
      native: [ContractDiagnostic("Unsupported argument", "test:2,1-2")],
      json: [ContractDiagnostic("Extraneous JSON object property", "test:1,10-13")])),

  BodyContractCase(
    id: "leftover block",
    source: PerSyntax(native: "a = 1\nb {\n}\n", json: #"{"a": 1, "b": {}}"#),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "a")]),
    attributes: ["a"],
    content: PerSyntax(
      native: [ContractDiagnostic("Unsupported block type", "test:2,1-2")],
      json: [ContractDiagnostic("Extraneous JSON object property", "test:1,10-13")]),
    leftover: PerSyntax(
      native: [ContractDiagnostic("Unsupported block type", "test:2,1-2")],
      json: [ContractDiagnostic("Extraneous JSON object property", "test:1,10-13")])),

  BodyContractCase(
    id: "matching labels",
    source: PerSyntax(native: "b \"x\" {\n}\n", json: #"{"b": {"x": {}}}"#),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "b", labelNames: ["name"])]),
    blocks: ["b x"]),

  // JSON has no syntax for a label beyond those of the schema: the extra
  // object level is the body of the block, with a property named "x".
  BodyContractCase(
    id: "too many labels",
    source: PerSyntax(native: "b \"x\" {\n}\n", json: #"{"b": {"x": {}}}"#),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "b")]),
    blocks: PerSyntax(native: [], json: ["b"]),
    content: PerSyntax(
      native: [ContractDiagnostic("Extraneous label for b", "test:1,3-6")], json: []),
    partial: PerSyntax(
      native: [ContractDiagnostic("Extraneous label for b", "test:1,3-6")], json: [])),

  BodyContractCase(
    id: "too few labels",
    source: PerSyntax(native: "b {\n}\n", json: #"{"b": {}}"#),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "b", labelNames: ["name"])]),
    content: PerSyntax(
      native: [ContractDiagnostic("Missing name for b", "test:1,3-4")],
      json: [ContractDiagnostic("Missing block label", "test:1,7-8")]),
    partial: PerSyntax(
      native: [ContractDiagnostic("Missing name for b", "test:1,3-4")],
      json: [ContractDiagnostic("Missing block label", "test:1,7-8")])),

  // The schema wants a block where the body has an attribute. The native
  // syntax sees an attribute that the schema does not name; JSON sees a
  // block whose value has the wrong type.
  BodyContractCase(
    id: "attribute where a block is expected",
    source: PerSyntax(native: "b = 1\n", json: #"{"b": 1}"#),
    schema: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "b")]),
    content: PerSyntax(
      native: [ContractDiagnostic("Unsupported argument", "test:1,1-2")],
      json: [ContractDiagnostic("Incorrect JSON value type", "test:1,7-8")]),
    partial: PerSyntax(
      native: [], json: [ContractDiagnostic("Incorrect JSON value type", "test:1,7-8")]),
    leftover: PerSyntax(
      native: [ContractDiagnostic("Unsupported argument", "test:1,1-2")], json: [])),

  // The schema wants an attribute where the body has a block. JSON cannot
  // tell them apart, so the object is the value of the attribute.
  BodyContractCase(
    id: "block where an attribute is expected",
    source: PerSyntax(native: "a {\n}\n", json: #"{"a": {}}"#),
    schema: HCLBodySchema(attributes: [HCLAttributeSchema(name: "a")]),
    attributes: PerSyntax(native: [], json: ["a"]),
    content: PerSyntax(
      native: [ContractDiagnostic("Unsupported block type", "test:1,1-2")], json: []),
    leftover: PerSyntax(
      native: [ContractDiagnostic("Unsupported block type", "test:1,1-2")], json: [])),
]

@Suite("Body contract")
struct HCLBodyContractTests {
  @Test(arguments: bodyContractCases, BodySyntax.allCases)
  func content(_ testCase: BodyContractCase, _ syntax: BodySyntax) {
    let body = syntax.parse(testCase.source)
    let (content, diagnostics) = body.content(matching: testCase.schema).pair
    let (attributes, blocks) = names(content)
    #expect(attributes == testCase.attributes[syntax])
    #expect(blocks == testCase.blocks[syntax])
    #expect(contract(diagnostics) == testCase.content[syntax])
  }

  @Test(arguments: bodyContractCases, BodySyntax.allCases)
  func partialContent(_ testCase: BodyContractCase, _ syntax: BodySyntax) {
    let body = syntax.parse(testCase.source)
    let (partial, diagnostics) = body.partialContent(matching: testCase.schema).pair
    let content = partial.content
    let remain = partial.remainder
    let (attributes, blocks) = names(content)
    #expect(attributes == testCase.attributes[syntax])
    #expect(blocks == testCase.blocks[syntax])
    #expect(contract(diagnostics) == testCase.partial[syntax])

    let (_, leftoverDiagnostics) = remain.content(matching: HCLBodySchema()).pair
    #expect(contract(leftoverDiagnostics) == testCase.leftover[syntax])
  }

  /// The attributes of a body with blocks. The attributes come back in
  /// spite of the error for the first block. JSON cannot tell a block from
  /// an attribute, so the object is an attribute.
  @Test(arguments: BodySyntax.allCases)
  func attributesOnlyWithBlocks(_ syntax: BodySyntax) {
    let body = syntax.parse(
      PerSyntax(native: "a = 1\nb {\n}\nc {\n}\n", json: #"{"a": 1, "b": {}}"#))
    let (attributes, diagnostics) = body.attributesOnly().pair
    let wantAttributes = PerSyntax(native: ["a"], json: ["a", "b"])
    #expect(attributes.keys.sorted() == wantAttributes[syntax])
    let wantDiagnostics = PerSyntax(
      native: [ContractDiagnostic("Unexpected \"b\" block", "test:2,1-2")], json: [])
    #expect(contract(diagnostics) == wantDiagnostics[syntax])
  }
}
