// Decoding into Swift types beyond the other tests: the diagnostics
// (checked against Go HCL), the evaluation context, the
// fields that encoding reads, and deeply nested blocks.

import Cty
import Foundation
import HCL
import TestSupport
import Testing

private struct Inner {
  var n: Int?
}

extension Inner: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.attribute("n", \.n)] }
  init(from fields: HCLDecodedFields<Self>) { n = fields[\.n] }
}

private struct Outer: HCLDecodable {
  let noodle: Inner
  let rest: [String: Int]
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodle), .remainingBody(\.rest)] }
  init(from fields: HCLDecodedFields<Self>) {
    noodle = fields[\.noodle]
    rest = fields[\.rest]
  }
}

private struct Tree {
  var name = ""
  var children: [Tree] = []
}

extension Tree: HCLDecodable {
  static var hclFields: [HCLField<Self>] {
    [.attribute("name", \.name, default: ""), .block("a", \.children)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    children = fields[\.children]
  }
}

/// A type that decodes nested blocks into a count, so that its value does
/// not nest as deep as the input. Its field type contains itself, so
/// decoding it at any depth needs `maximumBlockDepth: .max`.
private struct Depth {
  var levels = 0
  var inner: Depth? { nil }
}

extension Depth: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("a", \.inner)] }
  init(from fields: HCLDecodedFields<Self>) {
    levels = fields[\.inner].map { $0.levels + 1 } ?? 0
  }
}

private struct Service {
  var name = ""
  var port: Int?
  var listeners: [Inner] = []
  var settings = Inner()
}

extension Service: HCLDecodable {
  static var hclFields: [HCLField<Self>] {
    [
      .label("name", \.name),
      .attribute("port", \.port),
      .block("listener", \.listeners),
      .remainingBody(\.settings),
    ]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    port = fields[\.port]
    listeners = fields[\.listeners]
    settings = fields[\.settings]
  }
}

/// A type whose initializer rejects a port that is not above 1024.
private struct Checked: HCLDecodable {
  let port: Int
  static var hclFields: [HCLField<Self>] { [.attribute("port", \.port)] }
  init(from fields: HCLDecodedFields<Self>) throws(HCLDiagnostics) {
    port = fields[\.port]
    if port <= 1024 {
      throw [HCLDiagnostic(severity: .error, summary: "Port too low")]
    }
  }
}

/// A type with an optional attribute range, and the other values for a
/// body that is not in a block.
private struct Ranges: HCLDecodable {
  let label: String
  let definitionRange: HCLRange
  let portRange: HCLRange?
  let port: Int?
  static var hclFields: [HCLField<Self>] {
    [
      .label("name", \.label), .definitionRange(\.definitionRange),
      .attributeRange("port", \.portRange), .attribute("port", \.port),
    ]
  }
  init(from fields: HCLDecodedFields<Self>) {
    label = fields[\.label]
    definitionRange = fields[\.definitionRange]
    portRange = fields[\.portRange]
    port = fields[\.port]
  }
}

/// A value that decodes from a string, and that is not Encodable.
private struct Level: Decodable {
  let name: String
  init(from decoder: any Decoder) throws {
    name = try decoder.singleValueContainer().decode(String.self)
  }
}

private struct DecodeOnly: HCLDecodable {
  let level: Level
  static var hclFields: [HCLField<Self>] { [.attribute("level", \.level)] }
  init(from fields: HCLDecodedFields<Self>) { level = fields[\.level] }
}

private func parse(_ source: String) -> any HCLBody {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "test.hcl")
    .pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  return file.body
}

private func range(_ line: Int, _ startColumn: Int, _ endColumn: Int, byte: Int) -> HCLRange {
  HCLRange(
    filename: "test.hcl", start: HCLPosition(line: line, column: startColumn, byte: byte),
    end: HCLPosition(line: line, column: endColumn, byte: byte + endColumn - startColumn))
}

@Suite struct HCLTypedDecodeExtraTests {
  @Test func duplicateBlock() {
    let (value, diagnostics) = HCLDecoder().decode(
      Outer.self, from: parse("noodle {}\nnoodle {}\n")
    ).pair
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Duplicate noodle block")
    #expect(
      diagnostics.first?.detail
        == "Only one noodle block is allowed. Another was defined at test.hcl:1,1-7.")
    #expect(diagnostics.first?.subject == range(2, 1, 7, byte: 10))
    #expect(value == nil)
  }

  @Test func missingBlock() {
    let (value, diagnostics) = HCLDecoder().decode(Outer.self, from: parse("x = 1\n"))
      .pair
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Missing noodle block")
    #expect(diagnostics.first?.detail == "A noodle block is required.")
    #expect(diagnostics.first?.subject == range(1, 1, 1, byte: 0))
    #expect(value == nil)
  }

  @Test func remainingAttributesThatDoNotFit() {
    // Go HCL gives a partly decoded value. Here there is no value, but the
    // diagnostics have every error.
    let (value, diagnostics) = HCLDecoder().decode(
      Outer.self, from: parse("noodle {\n  n = true\n}\nm = 1\nm2 = \"a\"\n")
    ).pair
    #expect(
      diagnostics.map(\.detail) == [
        "Unsuitable value: a number is required",
        "Unsuitable value: number required, but have bool",
      ])
    #expect(diagnostics.map(\.subject) == [range(5, 7, 8, byte: 34), range(2, 7, 11, byte: 15)])
    #expect(value == nil)
  }

  @Test func evaluationContext() {
    let context = HCLEvaluationContext(variables: ["base": .number(8000)])
    let (service, diagnostics) = HCLDecoder(context: context).decode(
      Service.self, from: parse("port = base + 80\nlistener {\n  n = base\n}\nn = 3\n")
    ).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(service?.port == 8080)
    #expect(service?.listeners.map(\.n) == [8000])
    #expect(service?.settings.n == 3)
  }

  @Test func allErrors() {
    // Two attributes and a nested block that do not fit each give an
    // error, and there is no value.
    let (value, diagnostics) = HCLDecoder().decode(
      Service.self, from: parse("port = \"a\"\nlistener {\n  n = true\n}\nn = \"b\"\n")
    ).pair
    #expect(value == nil)
    #expect(diagnostics.count == 3)
    #expect(diagnostics.allSatisfy { $0.summary == "Unsuitable value type" })
  }

  @Test func initializerThrows() {
    let (value, diagnostics) = HCLDecoder().decode(Checked.self, from: parse("port = 80\n")).pair
    #expect(value == nil)
    #expect(diagnostics.map(\.summary) == ["Port too low"])

    // With an error in decoding, the initializer does not run.
    let (_, otherDiagnostics) = HCLDecoder().decode(
      Checked.self, from: parse("port = 80\nother = 1\n")
    ).pair
    #expect(otherDiagnostics.map(\.summary) == ["Unsupported argument"])

    let (accepted, acceptedDiagnostics) = HCLDecoder().decode(
      Checked.self, from: parse("port = 8080\n")
    ).pair
    #expect(acceptedDiagnostics.isEmpty, "\(acceptedDiagnostics)")
    #expect(accepted?.port == 8080)
  }

  @Test func valuesOutsideABlock() {
    let (value, diagnostics) = HCLDecoder().decode(Ranges.self, from: parse("\n")).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.label == "")
    #expect(value?.definitionRange == HCLRange.unknown)
    #expect(value?.portRange == nil)

    let (withPort, _) = HCLDecoder().decode(Ranges.self, from: parse("port = 1\n")).pair
    #expect(withPort?.portRange == range(1, 1, 9, byte: 0))
  }

  /// A type that is only decoded can hold a value that is not Encodable.
  @Test func decodeOnlyType() {
    let (value, diagnostics) = HCLDecoder().decode(
      DecodeOnly.self, from: parse("level = \"high\"\n")
    ).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.level.name == "high")
  }

  @Test func deeplyNestedBlocksOnASmallStack() async {
    let depth = 100_000
    let source = String(repeating: "a {\n", count: depth) + String(repeating: "}\n", count: depth)
    let body = parse(source)
    let result = await onSmallStack(body) { body in
      let (value, diagnostics) = HCLDecoder(maximumBlockDepth: .max).decode(Depth.self, from: body)
        .pair
      return (diagnostics.count, value?.levels)
    }
    #expect(result == (0, depth))
  }

  @Test func maximumBlockDepth() {
    let depth = 100
    let source =
      String(repeating: "a {\n", count: depth) + "name = \"leaf\"\n"
      + String(repeating: "}\n", count: depth)

    let (tree, diagnostics) = HCLDecoder(maximumBlockDepth: 64).decode(
      Tree.self, from: parse(source)
    ).pair
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Block nested too deeply")
    #expect(diagnostics.first?.detail == "This block is nested more than 64 levels deep.")
    #expect(diagnostics.first?.subject?.start.line == 65)
    // The block that is too deep has no value, so neither has the tree.
    #expect(tree == nil)

    let (atLimit, atLimitDiagnostics) = HCLDecoder(maximumBlockDepth: depth).decode(
      Tree.self, from: parse(source)
    ).pair
    #expect(atLimitDiagnostics.isEmpty, "\(atLimitDiagnostics)")
    var node = atLimit
    var levels = 0
    while let child = node?.children.first {
      levels += 1
      node = child
    }
    #expect(levels == depth)
    #expect(node?.name == "leaf")

    let (top, topDiagnostics) = HCLDecoder(maximumBlockDepth: 0).decode(
      Tree.self, from: parse("a {\n}\n")
    ).pair
    #expect(top == nil)
    #expect(topDiagnostics.first?.detail == "This block is nested more than 0 levels deep.")
  }
}
