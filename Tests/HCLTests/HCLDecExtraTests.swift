// More hcldec behavior. The expected diagnostics and values were checked
// against Go HCL at the pinned version.

import Cty
import HCL
import Testing

private func body(_ config: String) -> any HCLBody {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(config.utf8), filename: "t.hcl").pair
  #expect(diagnostics.isEmpty)
  return file.body
}

private func range(_ line: Int, _ startColumn: Int, _ endColumn: Int) -> HCLRange {
  // Only the lines and columns are compared, so the bytes come from the
  // real range.
  HCLRange(
    filename: "t.hcl", start: HCLPosition(line: line, column: startColumn, byte: 0),
    end: HCLPosition(line: line, column: endColumn, byte: 0))
}

/// The diagnostic as text: summary, detail, subject and
/// context, with ranges as `file:line,col-col`.
private func describe(_ diagnostic: HCLDiagnostic) -> String {
  func text(_ range: HCLRange?) -> String {
    guard let range else { return "<nil>" }
    return range.description
  }
  return
    "\(diagnostic.summary) | \(diagnostic.detail) | \(text(diagnostic.subject)) | \(text(diagnostic.context))"
}

/// A body that delegates to a native body, and is wholly unknown or has
/// marks for its value.
private struct ExtraBody: HCLBody {
  var inner: any HCLBody
  var isUnknown = false
  var valueMarks = CtyValueMarks()

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    inner.content(matching: schema)
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    inner.partialContent(matching: schema)
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    inner.attributesOnly()
  }

  var missingItemRange: HCLRange { inner.missingItemRange }
}

/// A body whose content has blocks with the given bodies.
private struct BlocksBody: HCLBody {
  var blocks: [(labels: [String], body: any HCLBody)]

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    let blocks = self.blocks.map {
      HCLBlock(
        type: "b", labels: $0.labels, body: $0.body, definitionRange: HCLRange.unknown,
        typeRange: HCLRange.unknown,
        labelRanges: $0.labels.map { _ in HCLRange.unknown })
    }
    return HCLResult(
      HCLBodyContent(attributes: [:], blocks: blocks, missingItemRange: HCLRange.unknown))
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    let (content, diagnostics) = self.content(matching: schema).pair
    return HCLResult(
      HCLPartial(content: content, remainder: HCLMergedBody([])), diagnostics: diagnostics)
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    HCLResult([:])
  }

  var missingItemRange: HCLRange { HCLRange.unknown }
}

@Suite struct HCLDecExtraTests {
  @Test func diagnosticsMatchTheReference() throws {
    let cases: [(String, HCLSpec, CtyValue, String)] = try [
      (
        "a = [1]\n", .attribute("a", as: .string), .unknown(.string),
        "Incorrect attribute value type | Inappropriate value for attribute \"a\": string required, but have tuple. | t.hcl:1,5-8 | t.hcl:1,1-8"
      ),
      (
        "b {}\nb {}\n", .block("b", content: .object([:])),
        .emptyObject,
        "Duplicate b block | Only one block of type \"b\" is allowed. Previous definition was at t.hcl:1,1-2. | t.hcl:2,1-2 | <nil>"
      ),
      (
        "b {}\nb {}\n", .blockAttributes("b", as: .string),
        .emptyMap(of: .string),
        "Duplicate b block | Only one block of type \"b\" is allowed. Previous definition was at t.hcl:1,1-2. | t.hcl:2,1-2 | <nil>"
      ),
      (
        "b \"x\" \"y\" {}\nb \"x\" \"y\" {}\n",
        .blockMap("b", labels: ["k1", "k2"], content: .object([:])),
        .map(["x": .map(["y": .emptyObject])]),
        "Duplicate b block | A block for b \"x\" \"y\" was already defined. The b labels must be unique. | t.hcl:2,1-10 | <nil>"
      ),
      (
        "b {}\nb {}\nb {}\n",
        .blockList("b", count: 5..., content: .object([:])),
        .list([.emptyObject, .emptyObject, .emptyObject]),
        "Insufficient b blocks | At least 5 \"b\" blocks are required. | t.hcl:1,1-1 | <nil>"
      ),
      (
        "b {}\nb {}\nb {}\n",
        .blockSet("b", count: ...1, content: .object([:])),
        .set([.emptyObject]),
        "Too many b blocks | No more than 1 \"b\" blocks are allowed | t.hcl:2,3-3 | <nil>"
      ),
      (
        "b {\n a = true\n}\nb {\n a = 1\n}\n",
        .blockList("b", content: .attribute("a", as: .dynamic)),
        .dynamic,
        "Unconsistent argument types in b blocks | Corresponding attributes in all blocks of this type must be the same. | t.hcl:2,6-10 | <nil>"
      ),
      (
        "a = 2\n",
        .attribute("a", as: .number).transformed(
          by: CtyFunction(
            parameters: [CtyFunction.Parameter(name: "v", type: .number)],
            returning: .string,
            implementation: { _, _ in throw CtyError("boom") })),
        .unknown(.string),
        "Transform function failed | Decoder transform returned an error: boom | t.hcl:1,5-6 | <nil>"
      ),
    ]
    for (config, spec, want, wantDiagnostic) in cases {
      let (got, diagnostics) = spec.decode(body(config)).pair
      #expect(got == want, "\(config): got \(got.debugDescription)")
      #expect(diagnostics.map(describe) == [wantDiagnostic], "\(config)")
    }
  }

  @Test func blockAttrsInvalidValue() throws {
    let (got, diagnostics) = HCLSpec.blockAttributes("b", as: .string).decode(
      body("b {\n  x = [1]\n  y = \"ok\"\n}\n")
    ).pair
    #expect(try got == .map(["x": .unknown(.string), "y": .string("ok")]))
    #expect(
      diagnostics.map(describe) == [
        "Invalid attribute value | Invalid value for attribute of \"b\" block: string required, but have tuple. | t.hcl:2,7-10 | t.hcl:2,3-10"
      ])
  }

  @Test func transformExprSpec() {
    let (expression, _) = HCLSyntax.parseExpression(Array("v + 1".utf8), filename: "e.hcl").pair
    let spec = HCLSpec.attribute("a", as: .number).transformed(by: expression, variable: "v")
    #expect(spec.impliedType == .number)

    let (got, diagnostics) = spec.decode(body("a = 2\n")).pair
    #expect(got == .number(3))
    #expect(diagnostics.isEmpty)

    // An error of the wrapped spec stops the transform.
    let (failed, failedDiagnostics) = spec.decode(body("a = \"x\"\n")).pair
    #expect(failed == .unknown(.number))
    #expect(
      failedDiagnostics.map(describe) == [
        "Incorrect attribute value type | Inappropriate value for attribute \"a\": a number is required. | t.hcl:1,5-8 | t.hcl:1,1-8"
      ])

    // The transform context is the parent of the context of the
    // expression.
    let (scaled, _) = HCLSyntax.parseExpression(Array("v * k".utf8), filename: "e.hcl").pair
    let withParent = HCLSpec.attribute("a", as: .number).transformed(
      by: scaled, variable: "v", in: HCLEvaluationContext(variables: ["k": .number(10)]))
    #expect(withParent.decode(body("a = 2\n")).value == .number(20))
  }

  @Test func transformFuncSpecImpliedType() {
    let spec = HCLSpec.attribute("a", as: .number).transformed(
      by: CtyFunction(
        parameters: [CtyFunction.Parameter(name: "v", type: .number)],
        returning: .string,
        implementation: { arguments, _ in try arguments[0].converted(to: .string) }))
    #expect(spec.impliedType == .string)
    #expect(spec.decode(body("a = 2\n")).value == .string("2"))
  }

  @Test func exprSpec() {
    let (expression, _) = HCLSyntax.parseExpression(Array("x".utf8), filename: "e.hcl").pair
    let spec = HCLSpec.expression(expression)
    #expect(spec.impliedType == .dynamic)
    #expect(spec.variables(in: body("")).map(\.rootName) == ["x"])
    let context = HCLEvaluationContext(variables: ["x": .true])
    #expect(spec.decode(body(""), in: context).value == .true)
    #expect(spec.sourceRange(in: body("")) == expression.range)
  }

  @Test func schemaChildBlockTypesAndImpliedType() {
    let spec: HCLSpec = [
      "a": .attribute("a", as: .string, isRequired: true),
      "b": .blockList("b", content: .label(0, named: "n")),
      "c": .blockAttributes("c", as: .string).defaulting(to: .attribute("d", as: .string)),
    ]
    // As in Go HCL, a DefaultSpec gives the schemas of its specs, and they
    // give them again when they are visited.
    let schema = spec.impliedSchema
    #expect(
      schema.attributes.map { "\($0.name) \($0.isRequired)" } == ["a true", "d false", "d false"])
    #expect(schema.blocks.map(\.type) == ["b", "c", "c"])
    #expect(schema.blocks.map(\.labelNames) == [["n"], [], []])

    let children = spec.blockContentSpecs
    #expect(children.keys.sorted() == ["b", "c"])
    #expect(children["b"]?.impliedType == .string)

    #expect(
      spec.impliedType
        == .object(["a": .string, "b": .list(.string), "c": .map(.string)]))
    #expect(HCLSpec.object([:]).impliedType == .emptyObject)
    #expect(HCLSpec.tuple([]).impliedType == .emptyTuple)
  }

  @Test func missingLabelSpecNames() {
    // A gap in the label indexes gets a placeholder name.
    let spec = HCLSpec.block(
      "b",
      content: .tuple([
        .label(2, named: "c"),
        .label(0, named: "a"),
      ]))
    #expect(spec.impliedSchema.blocks.map(\.labelNames) == [["a", "missing01", "c"]])
  }

  @Test func partialDecode() {
    let (decoded, diagnostics) = HCLSpec.attribute("a", as: .string).decodePartially(
      body("a = \"x\"\nz = 1\n")
    ).pair
    let got = decoded.content
    let remain = decoded.remainder
    #expect(got == .string("x"))
    #expect(diagnostics.isEmpty)
    #expect(remain.attributesOnly().value.keys.sorted() == ["z"])
  }

  @Test func customDecodeAttribute() {
    // An AttributeSpec of a type with a custom expression decoder takes the
    // expression, not its value, as in Go HCL.
    let (got, diagnostics) = HCLSpec.attribute("a", as: HCLCustomDecode.expressionType).decode(
      body("a = x + y\n")
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(HCLCustomDecode.expression(from: got)?.range == range(1, 5, 10).withBytes(4, 9))

    let (map, mapDiagnostics) = HCLSpec.blockAttributes("b", as: HCLCustomDecode.expressionType)
      .decode(body("b {\n  e = undefined\n}\n")).pair
    #expect(mapDiagnostics.isEmpty)
    let element = map.element(at: .string("e"))
    #expect(HCLCustomDecode.expression(from: element)?.variables.map(\.rootName) == ["undefined"])
  }

  @Test func customDecoderOfAnotherTypeInBlockAttrs() {
    // The decoder breaks its rule: it gives a string, not a value of its
    // capsule type. The map cannot hold it with the capsule value of the
    // decoder that fails, so the decode gives an error, not a map.
    struct Thing {}
    let type = CtyType.capsule(
      "thing", Thing.self,
      operations: CtyCapsuleOperations(extensionData: { key in
        guard key as? HCLCustomDecode.ExtensionKey == .customExpressionDecoder else {
          return nil
        }
        let decoder: HCLCustomDecode.DecoderFunction = { expression, _ in
          let (value, _) = expression.evaluate().pair
          return HCLResult(value == .true ? .string("wrong") : nil)
        }
        return decoder
      }))
    let (got, diagnostics) = HCLSpec.blockAttributes("b", as: type).decode(
      body("b {\n  x = true\n  y = false\n}\n")
    ).pair
    #expect(got == .unknown(.map(type)))
    // The order of the attributes in the map is not fixed, so the message
    // can name the two types in either order.
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Invalid attribute values")
    #expect(
      diagnostics.first?.detail.hasPrefix(
        "The attributes of \"b\" block have inconsistent types: inconsistent map element types"
      ) == true)
    #expect(diagnostics.first?.subject == range(1, 1, 2).withBytes(0, 1))
  }

  @Test func unknownAndMarkedBodies() throws {
    let plain = body("")
    let marks = CtyValueMarks("sensitive")
    let marked = ExtraBody(inner: plain, valueMarks: marks)
    let unknown = ExtraBody(inner: plain, isUnknown: true)
    let nested = HCLSpec.object([:])

    let list = HCLSpec.blockList("b", content: nested)
    let markedBlocks = BlocksBody(blocks: [([], marked), ([], plain)])
    #expect(
      try list.decode(markedBlocks).value
        == .list([CtyValue.emptyObject.marked("sensitive"), .emptyObject]))
    let unknownBlocks = BlocksBody(blocks: [([], plain), ([], unknown)])
    #expect(
      list.decode(unknownBlocks).value
        == .unknown(.list(.emptyObject)))
    #expect(
      HCLSpec.blockSet("b", content: nested).decode(unknownBlocks).value
        == .unknown(.set(.emptyObject)))
    #expect(
      HCLSpec.blockTuple("b", content: nested).decode(unknownBlocks).value == .dynamic)

    let map = HCLSpec.blockMap("b", labels: ["k"], content: nested)
    #expect(
      try map.decode(BlocksBody(blocks: [(["x"], marked)])).value
        == .map(["x": CtyValue.emptyObject.marked("sensitive")]))
    #expect(
      map.decode(BlocksBody(blocks: [(["x"], plain), (["y"], unknown)]))
        .value == .unknown(.map(.emptyObject)))
    #expect(
      HCLSpec.blockObject("b", labels: ["k"], content: nested).decode(
        BlocksBody(blocks: [(["x"], unknown)])
      ).value == .dynamic)
  }
}

extension HCLRange {
  fileprivate func withBytes(_ start: Int, _ end: Int) -> HCLRange {
    HCLRange(
      filename: filename,
      start: HCLPosition(line: self.start.line, column: self.start.column, byte: start),
      end: HCLPosition(line: self.end.line, column: self.end.column, byte: end))
  }
}
