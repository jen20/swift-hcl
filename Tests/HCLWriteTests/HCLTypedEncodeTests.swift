import Cty
import Foundation
import HCL
import HCLWrite
import TestSupport
import Testing

/// The types of ExampleEncodeIntoBody.
private struct Service: Equatable {
  let name: String
  let exe: [String]
}

extension Service: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] {
    [.label("name", \.name), .attribute("executable", \.exe)]
  }

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    exe = fields[\.exe]
  }
}

private struct Constraints: Equatable {
  let os: String
  let arch: String
}

extension Constraints: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] {
    [.attribute("os", \.os), .attribute("arch", \.arch)]
  }

  init(from fields: HCLDecodedFields<Self>) {
    os = fields[\.os]
    arch = fields[\.arch]
  }
}

private struct App: Equatable {
  let name: String
  let desc: String
  let constraints: Constraints?
  let services: [Service]
}

extension App: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] {
    [
      .attribute("name", \.name),
      .attribute("description", \.desc),
      .block("constraints", \.constraints),
      .block("service", \.services),
    ]
  }

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    desc = fields[\.desc]
    constraints = fields[\.constraints]
    services = fields[\.services]
  }
}

private let exampleApp = App(
  name: "awesome-app",
  desc: "Such an awesome application",
  constraints: Constraints(os: "linux", arch: "amd64"),
  services: [
    Service(name: "web", exe: ["./web", "--listen=:8080"]),
    Service(name: "worker", exe: ["./worker"]),
  ])

private let exampleOutput = """
  name        = "awesome-app"
  description = "Such an awesome application"

  constraints {
    os   = "linux"
    arch = "amd64"
  }

  service "web" {
    executable = ["./web", "--listen=:8080"]
  }
  service "worker" {
    executable = ["./worker"]
  }

  """

/// The text without spaces, so that a test can compare the lines and
/// tokens of the output without the alignment that the formatter adds.
func withoutSpaces(_ text: String) -> String {
  text.filter { $0 != " " }
}

@Suite struct HCLTypedEncodeTests {
  @Test("ExampleEncodeIntoBody")
  func exampleEncodeIntoBody() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(exampleApp, into: file.body)
    #expect(String(decoding: file.bytes, as: UTF8.self) == exampleOutput)
  }

  /// ExampleEncodeIntoBody with the spaces removed: the lines, blank lines
  /// and tokens are the same as those of Go HCL.
  @Test("ExampleEncodeIntoBody without spaces")
  func exampleEncodeIntoBodyWithoutSpaces() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(exampleApp, into: file.body)
    #expect(
      withoutSpaces(String(decoding: file.bytes, as: UTF8.self)) == withoutSpaces(exampleOutput))
  }
}

/// A type with every kind of field that encoding ignores, between the
/// fields that it encodes. The fields are `var`s with values, so that the
/// test can make the value with `init()`.
private struct Everything {
  var name = "n"
  var count: Int? = 2
  var missing: String?
  var expression: any HCLExpression = HCLConstantExpression(.true, range: HCLRange.unknown)
  var optionalExpression: (any HCLExpression)?
  var attribute: HCLAttribute?
  var tags: [String: String] = ["a": "b"]
  var nothing: Constraints?
  var services: [Service] = []
  var first: Constraints = Constraints(os: "x", arch: "y")
  var empty: [Service] = []
  var second: [Service] = [Service(name: "s", exe: [])]
  var remain: (any HCLBody)?
  var body: [String: String] = ["c": "d"]
  var definitionRange = HCLRange.unknown
  var typeRange = HCLRange.unknown
  var label = "ignored"
  var after = true

  static var hclFields: [HCLCodableField<Self>] {
    [
      .label("label", \.label),
      .attribute("name", \.name),
      .attribute("count", \.count, default: 2),
      .attribute("missing", \.missing),
      .attribute("expression", \.expression),
      .attribute("optional_expression", \.optionalExpression),
      .attribute("attribute", \.attribute),
      .attribute("tags", \.tags),
      .block("nothing", \.nothing),
      .block("services", \.services),
      .block("first", \.first),
      .block("empty", \.empty),
      .block("second", \.second),
      .remainingBody(\.remain),
      .body(\.body),
      .definitionRange(\.definitionRange),
      .typeRange(\.typeRange),
      .attribute("after", \.after),
    ]
  }
}

extension Everything: HCLCodable {
  /// The tests only encode the type, so it ignores the decoded values.
  init(from fields: HCLDecodedFields<Self>) {
    self.init()
  }
}

/// A block that holds blocks of its own type.
private struct EncodeTree {
  let children: [EncodeTree]
}

extension EncodeTree: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] { [.block("a", \.children)] }
  init(from fields: HCLDecodedFields<Self>) { children = fields[\.children] }
}

/// A value whose `encode(to:)` throws.
private struct Unencodable: Codable {
  struct Failure: Error {}

  init() {}
  init(from decoder: any Decoder) throws {
    _ = try decoder.singleValueContainer().decode(String.self)
  }
  func encode(to encoder: any Encoder) throws { throw Failure() }
}

private struct HasUnencodable {
  let value: Unencodable?
}

extension HasUnencodable: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] { [.attribute("value", \.value)] }
  init(from fields: HCLDecodedFields<Self>) { value = fields[\.value] }
}

@Suite struct HCLTypedEncodeExtraTests {
  /// Encoding ignores expression, attribute, remain, body, range and label
  /// fields and nil fields. A blank line comes before a group of blocks of
  /// one field, and before an attribute after blocks. A block field with no
  /// blocks still ends the group, as in Go HCL.
  @Test func ignoredFieldsAndLayout() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(Everything(), into: file.body)
    #expect(
      withoutSpaces(String(decoding: file.bytes, as: UTF8.self))
        == withoutSpaces(
          """
          name = "n"
          count = 2
          tags = {
            a = "b"
          }

          first {
            os = "x"
            arch = "y"
          }

          second "s" {
            executable = []
          }

          after = true

          """))
  }

  /// encode(_:into:) replaces the content of the body.
  @Test func replacesTheBody() throws {
    let source = "old = 1\nos = \"old\"\nold_block {\n}\n"
    let (parsed, diagnostics) = HCLWrite.parseConfiguration(Array(source.utf8), filename: "").pair
    try #require(!diagnostics.hasErrors, "\(diagnostics)")
    let file = try #require(parsed)
    try HCLEncoder().encode(Constraints(os: "linux", arch: "amd64"), into: file.body)
    #expect(file.body.attribute(named: "old") == nil)
    #expect(file.body.blocks.isEmpty)
    #expect(
      withoutSpaces(String(decoding: file.bytes, as: UTF8.self))
        == withoutSpaces("os = \"linux\"\narch = \"amd64\"\n"))

    try HCLEncoder().encode(Constraints(os: "darwin", arch: "arm64"), into: file.body)
    #expect(
      withoutSpaces(String(decoding: file.bytes, as: UTF8.self))
        == withoutSpaces("os = \"darwin\"\narch = \"arm64\"\n"))
  }

  /// encodeAsBlock gives the block the labels of the label fields.
  @Test func encodeAsBlock() throws {
    let block = try HCLEncoder().encode(
      Service(name: "two words", exe: ["./web"]), asBlock: "service-group")
    let file = HCLWrite.File()
    file.body.append(block)
    let parsed = try mustParseConfig(String(decoding: file.bytes, as: UTF8.self))
    let saved = try #require(parsed.body.blocks.first)
    #expect(saved.type == "service-group")
    #expect(saved.labels == ["two words"])
    #expect(block.body.attributes.keys.sorted() == ["executable"])
    #expect(block.body.blocks.isEmpty)
  }

  /// The source that encoding gives decodes to the same value.
  @Test func roundTrip() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(exampleApp, into: file.body)
    let (parsed, parseDiagnostics) = HCLSyntax.parseConfiguration(file.bytes, filename: "test.hcl")
      .pair
    try #require(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
    let body = parsed.body
    let (decoded, diagnostics) = HCLDecoder().decode(App.self, from: body).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(decoded == exampleApp)
  }

  /// Encoding does not recurse for nested blocks. The test runs
  /// on a 512 KiB stack, which recursion overflows.
  @Test func deeplyNestedBlocksOnASmallStack() async {
    let depth = 2_000
    var tree = EncodeTree(children: [])
    for _ in 0..<depth {
      tree = EncodeTree(children: [tree])
    }
    let braces = await onSmallStack(tree) { tree in
      let file = HCLWrite.File()
      try? HCLEncoder().encode(tree, into: file.body)
      return file.bytes.count { $0 == UInt8(ascii: "{") }
    }
    #expect(braces == depth)
  }

  /// A value that cannot be encoded gives an error that names the
  /// attribute, and leaves the body as it was.
  @Test func valueThatCannotBeEncoded() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(Constraints(os: "linux", arch: "amd64"), into: file.body)
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(HasUnencodable(value: Unencodable()), into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.typeName.hasSuffix("HasUnencodable") && error.name == "value"
        && error.underlyingError is Unencodable.Failure
    }
    #expect(file.bytes == before)
  }

  /// A block field with no blocks does not change the layout: a blank
  /// line still separates the blocks before it from the attribute after
  /// it.
  @Test func emptyBlockFieldKeepsTheBlankLine() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(EmptyBlocksBetween(), into: file.body)
    #expect(
      String(decoding: file.bytes, as: UTF8.self)
        == "a = 1\n\nfirst {\n  os   = \"a\"\n  arch = \"b\"\n}\n\nb = 2\n")
  }

  /// A remain dictionary with a key that an attribute field also writes
  /// gives an error that names it, as the body would hold the name once.
  @Test func remainKeyThatAnAttributeWrites() throws {
    var value = DictionaryRemain()
    value.rest["name"] = [9]
    let file = HCLWrite.File()
    #expect {
      try HCLEncoder().encode(value, into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.typeName.hasSuffix("DictionaryRemain") && error.name == "name"
        && error.name == "name" && error.reasonName == "duplicateName"
    }
    #expect(file.bytes.isEmpty)
  }

  @Test(arguments: ["name", "alias"])
  func remainKeyThatAnAbsentAttributeWouldRead(_ key: String) throws {
    var value = DictionaryRemain()
    value.name = nil
    value.rest[key] = [9]
    let file = try mustParseConfig("old = 1\n")
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(value, into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == key && error.reasonName == "duplicateName"
    }
    #expect(file.bytes == before)
  }

  @Test(arguments: ["", "two words", "1name", "\u{FEFF}name"])
  func invalidRemainKey(_ key: String) throws {
    var value = DictionaryRemain()
    value.rest[key] = [9]
    let file = try mustParseConfig("old = 1\n")
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(value, into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == key
        && error.name == key && error.reasonName == "invalidAttributeName"
    }
    #expect(file.bytes == before)
  }

  /// A remain type with blocks of a type that a block field of the outer
  /// type also writes gives an error. With no blocks in one of the fields,
  /// the names do not clash.
  @Test func remainBlocksThatABlockFieldWrites() throws {
    var value = ClashingBlocks()
    #expect {
      try HCLTyped.encodedContent(of: value)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.typeName.hasSuffix("RemainBlocks") && error.name == "item"
    }
    value.items = []
    _ = try HCLTyped.encodedContent(of: value)
  }
}

private struct EmptyBlocksBetween: HCLCodable {
  var a = 1
  var first = [Constraints(os: "a", arch: "b")]
  var second: [Constraints] = []
  var b = 2

  static var hclFields: [HCLCodableField<Self>] {
    [
      .attribute("a", \.a), .block("first", \.first), .block("second", \.second),
      .attribute("b", \.b),
    ]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    a = fields[\.a]
    first = fields[\.first]
    second = fields[\.second]
    b = fields[\.b]
  }
}

private struct RemainBlocks: Equatable, HCLCodable {
  var items = [Constraints(os: "a", arch: "b")]

  static var hclFields: [HCLCodableField<Self>] { [.block("item", \.items)] }

  init() {}

  init(from fields: HCLDecodedFields<Self>) { items = fields[\.items] }
}

private struct ClashingBlocks: Equatable, HCLCodable {
  var items = [Constraints(os: "c", arch: "d")]
  var rest = RemainBlocks()

  static var hclFields: [HCLCodableField<Self>] {
    [.block("item", \.items), .remainingBody(\.rest)]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    items = fields[\.items]
    rest = fields[\.rest]
  }
}

// MARK: - Round trips for each kind of field

/// Each kind of attribute field, with values that encode.
private struct Attributes: Equatable, HCLCodable {
  var required = 1
  var optional: String? = "x"
  var absent: String?
  var withDefault = true
  var optionalWithDefault: Int? = 2
  var nilWithDefault: Int?

  static var hclFields: [HCLCodableField<Self>] {
    [
      .attribute("required", \.required),
      .attribute("optional", \.optional),
      .attribute("absent", \.absent),
      .attribute("with_default", \.withDefault, default: false),
      .attribute("optional_with_default", \.optionalWithDefault, default: 3),
      .attribute("nil_with_default", \.nilWithDefault, default: nil),
    ]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    required = fields[\.required]
    optional = fields[\.optional]
    absent = fields[\.absent]
    withDefault = fields[\.withDefault]
    optionalWithDefault = fields[\.optionalWithDefault]
    nilWithDefault = fields[\.nilWithDefault]
  }
}

/// A block with two labels.
private struct Labeled: Equatable, HCLCodable {
  var kind: String
  var name: String
  var size: Int

  static var hclFields: [HCLCodableField<Self>] {
    [.label("kind", \.kind), .label("name", \.name), .attribute("size", \.size)]
  }

  init(kind: String, name: String, size: Int) {
    self.kind = kind
    self.name = name
    self.size = size
  }

  init(from fields: HCLDecodedFields<Self>) {
    kind = fields[\.kind]
    name = fields[\.name]
    size = fields[\.size]
  }
}

/// Each kind of block field.
private struct Blocks: Equatable, HCLCodable {
  var single = Labeled(kind: "a", name: "one", size: 1)
  var optional: Labeled? = Labeled(kind: "b", name: "two", size: 2)
  var absent: Labeled?
  var array = [Labeled(kind: "c", name: "three", size: 3), Labeled(kind: "c", name: "", size: 4)]
  var list: HCLBlockList<Labeled> = [Labeled(kind: "d", name: "five", size: 5)]

  static var hclFields: [HCLCodableField<Self>] {
    [
      .block("single", \.single),
      .block("optional", \.optional),
      .block("absent", \.absent),
      .block("array", \.array),
      .block("list", \.list),
    ]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    single = fields[\.single]
    optional = fields[\.optional]
    absent = fields[\.absent]
    array = fields[\.array]
    list = fields[\.list]
  }
}

/// A remain field that decodes into a type.
private struct TypedRemain: Equatable, HCLCodable {
  var name = "n"
  var rest = Attributes()

  static var hclFields: [HCLCodableField<Self>] {
    [.attribute("name", \.name), .remainingBody(\.rest)]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    rest = fields[\.rest]
  }
}

/// A remain field that decodes into a dictionary of attributes.
private struct DictionaryRemain: Equatable, HCLCodable {
  var name: String? = "n"
  var alias: String?
  var rest = ["b": [1, 2], "a": [3]]

  static var hclFields: [HCLCodableField<Self>] {
    [.attribute("name", \.name), .remainingBody(\.rest), .attribute("alias", \.alias)]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    rest = fields[\.rest]
    alias = fields[\.alias]
  }
}

/// A body field holds the whole body, which the other fields write.
private struct WholeBody: Equatable, HCLCodable {
  var first = 1
  var second = 2
  var body: [String: Int] = ["first": 1, "second": 2]

  static var hclFields: [HCLCodableField<Self>] {
    [.attribute("first", \.first), .attribute("second", \.second), .body(\.body)]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    first = fields[\.first]
    second = fields[\.second]
    body = fields[\.body]
  }
}

/// Range fields do not encode: decoding gives the ranges of the new
/// source.
private struct WithRanges: HCLCodable {
  var name = "x"
  var size = 1
  var definitionRange = HCLRange.unknown
  var typeRange = HCLRange.unknown
  var labelRange = HCLRange.unknown
  var attributeRange = HCLRange.unknown
  var attributeNameRange: HCLRange?
  var attributeValueRange: HCLRange?

  static var hclFields: [HCLCodableField<Self>] {
    [
      .label("name", \.name),
      .attribute("size", \.size),
      .definitionRange(\.definitionRange),
      .typeRange(\.typeRange),
      .labelRange("name", \.labelRange),
      .attributeRange("size", \.attributeRange),
      .attributeNameRange("size", \.attributeNameRange),
      .attributeValueRange("size", \.attributeValueRange),
    ]
  }

  init() {}

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    size = fields[\.size]
    definitionRange = fields[\.definitionRange]
    typeRange = fields[\.typeRange]
    labelRange = fields[\.labelRange]
    attributeRange = fields[\.attributeRange]
    attributeNameRange = fields[\.attributeNameRange]
    attributeValueRange = fields[\.attributeValueRange]
  }
}

private struct HasRanges: HCLCodable {
  var block = WithRanges()
  static var hclFields: [HCLCodableField<Self>] { [.block("block", \.block)] }
  init() {}
  init(from fields: HCLDecodedFields<Self>) { block = fields[\.block] }
}

/// The value that decoding the encoded value gives.
private func roundTrip<T: HCLCodable>(_ value: T) throws -> T? {
  let file = HCLWrite.File()
  try HCLEncoder().encode(value, into: file.body)
  let (parsed, parseDiagnostics) = HCLSyntax.parseConfiguration(file.bytes, filename: "test.hcl")
    .pair
  #expect(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
  let (decoded, diagnostics) = HCLDecoder().decode(T.self, from: parsed.body).pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  return decoded
}

/// For each kind of field, decoding the encoded value gives the value.
@Suite struct HCLTypedEncodeRoundTripTests {
  @Test func attributes() throws {
    var value = Attributes()
    #expect(try roundTrip(value) == value)
    value.optional = nil
    value.optionalWithDefault = nil
    value.nilWithDefault = 7
    #expect(try roundTrip(value) == value)
  }

  @Test func blocksAndLabels() throws {
    var value = Blocks()
    #expect(try roundTrip(value) == value)
    value.optional = nil
    value.array = []
    value.list = []
    #expect(try roundTrip(value) == value)
  }

  @Test func remainOfAType() throws {
    let value = TypedRemain()
    #expect(try roundTrip(value) == value)
  }

  @Test func remainOfAttributes() throws {
    let value = DictionaryRemain()
    #expect(try roundTrip(value) == value)
  }

  /// The attributes of a dictionary remain field come in the order of
  /// their names.
  @Test func remainOfAttributesInOrder() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(DictionaryRemain(), into: file.body)
    #expect(
      withoutSpaces(String(decoding: file.bytes, as: UTF8.self))
        == withoutSpaces("name = \"n\"\na = [3]\nb = [1, 2]\n"))
  }

  /// A body field does not encode: the other fields write the body.
  @Test func body() throws {
    let value = WholeBody()
    #expect(try roundTrip(value) == value)
  }

  /// Range fields do not encode, and decoding gives the ranges in the new
  /// source.
  @Test func ranges() throws {
    let decoded = try #require(try roundTrip(HasRanges()))
    #expect(decoded.block.name == "x")
    #expect(decoded.block.size == 1)
    #expect(decoded.block.definitionRange.start.line == 2)
    #expect(decoded.block.attributeNameRange?.start.line == 3)
  }
}
