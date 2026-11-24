import Cty
import HCL
import HCLWrite
import Testing

private struct Literal<Value: Codable & SendableMetatype> {
  let value: Value
}

extension Literal: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] { [.attribute("value", \.value)] }
  init(from fields: HCLDecodedFields<Self>) { value = fields[\.value] }
}

private struct Parent {
  let name: String
  let child: Literal<CtyValue>
}

extension Parent: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] {
    [.attribute("name", \.name), .block("child", \.child)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    child = fields[\.child]
  }
}

private struct InvalidBlocks {
  var empty: Literal<Int>?
  var spaced: Literal<Int>?
  var numeric: Literal<Int>?
}

extension InvalidBlocks: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] {
    [.block("", \.empty), .block("two words", \.spaced), .block("1name", \.numeric)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    empty = fields[\.empty]
    spaced = fields[\.spaced]
    numeric = fields[\.numeric]
  }
}

@Suite struct HCLTypedEncodingValidationTests {
  @Test(arguments: [Double.nan, .infinity, -.infinity])
  func nonFiniteNumber(_ number: Double) throws {
    let file = try mustParseConfig("old = 1\n")
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(Literal(value: number), into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == "value" && (error.underlyingError as? CtyPathError)?.path == CtyPath()
    }
    #expect(file.bytes == before)
  }

  @Test(arguments: [
    CtyValue.unknown(.string), .string("private").marked("sensitive"), .null(.bool).marked("tag"),
    .capsule(.capsule("integer", Int.self), 1), .negativeInfinity,
  ])
  func invalidElementInChildBlock(_ element: CtyValue) throws {
    let child = Literal(value: CtyValue.object(["list": .tuple([element])]))
    let file = try mustParseConfig("old = 1\n")
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(Parent(name: "parent", child: child), into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == "value" && error.typeName == String(reflecting: Literal<CtyValue>.self)
        && (error.underlyingError as? CtyPathError)?.path == .attribute("list").appendingIndex(0)
    }
    #expect(file.bytes == before)
  }

  @Test func representableLiterals() throws {
    let number = try CtyValue.number(parsing: "1e400")
    let value = CtyValue.tuple([.null(.number), number])
    let file = HCLWrite.File()
    try HCLEncoder().encode(Literal(value: value), into: file.body)
    let (parsed, diagnostics) = HCLSyntax.parseConfiguration(file.bytes, filename: "test.hcl").pair
    try #require(diagnostics.isEmpty)
    let (attrs, attrDiagnostics) = parsed.body.attributesOnly().pair
    try #require(attrDiagnostics.isEmpty)
    let literal = try #require(attrs["value"])
    let (result, valueDiagnostics) = literal.expression.evaluate().pair
    #expect(valueDiagnostics.isEmpty)
    #expect(result == .tuple([.null(.dynamic), number]))
  }

  @Test(arguments: ["", "two words", "1name"])
  func invalidOuterBlockType(_ name: String) {
    #expect {
      try HCLEncoder().encode(Literal(value: 1), asBlock: name)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == name
        && error.name == name && error.reasonName == "invalidBlockTypeName"
    }
  }

  @Test(arguments: ["", "two words", "1name"])
  func invalidNestedBlockType(_ name: String) throws {
    var blocks = InvalidBlocks()
    switch name {
    case "": blocks.empty = Literal(value: 1)
    case "two words": blocks.spaced = Literal(value: 1)
    default: blocks.numeric = Literal(value: 1)
    }
    let file = try mustParseConfig("old = 1\n")
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(blocks, into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == name
        && error.name == name && error.reasonName == "invalidBlockTypeName"
    }
    #expect(file.bytes == before)
  }

  @Test func absentBlocksDoNotWriteNames() throws {
    let file = HCLWrite.File()
    try HCLEncoder().encode(InvalidBlocks(), into: file.body)
    #expect(file.bytes.isEmpty)
  }
}

private struct RemainingLiterals {
  let rest: [String: CtyValue]
}

extension RemainingLiterals: HCLCodable {
  static var hclFields: [HCLCodableField<Self>] { [.remainingBody(\.rest)] }
  init(from fields: HCLDecodedFields<Self>) { rest = fields[\.rest] }
}

extension HCLTypedEncodingValidationTests {
  @Test func invalidRemainingAttribute() throws {
    let file = try mustParseConfig("old = 1\n")
    let before = file.bytes
    #expect {
      try HCLEncoder().encode(RemainingLiterals(rest: ["extra": .dynamic]), into: file.body)
    } throws: { error in
      guard let error = error as? HCLEncodingError else { return false }
      return error.name == "extra" && error.underlyingError is CtyPathError
    }
    #expect(file.bytes == before)
  }
}
