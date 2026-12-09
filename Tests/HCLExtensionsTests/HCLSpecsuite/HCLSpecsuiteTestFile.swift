import Cty
import HCL
import HCLExtensions

extension HCLSpecsuite {
  /// The expectations of a test: a `.t` file.
  struct TestFile {
    /// The expected value, or `nil` if the test does not give one.
    var result: CtyValue?
    var resultType: CtyType = .dynamic

    var checksTraversals = false
    var expectedTraversals: [ExpectTraversal] = []

    var expectedDiagnostics: [ExpectDiagnostic] = []

    var resultRange = HCLRange.unknown
    var resultTypeRange = HCLRange.unknown

    struct ExpectTraversal {
      var traversal: HCLTraversal
      var range: HCLRange
      var declRange: HCLRange
    }

    struct ExpectDiagnostic {
      var severity: HCLDiagnosticSeverity
      var range: HCLRange
      var declRange: HCLRange
    }
  }
}

extension HCLSpecsuite.Runner {
  func loadTestFile(_ filename: String) -> HCLResult<HCLSpecsuite.TestFile?> {
    var (file, diagnostics) = parser.parse(contentsOf: filename, as: .native).pair
    guard let file, !diagnostics.hasErrors else { return HCLResult(nil, diagnostics: diagnostics) }

    let (content, contentDiagnostics) = file.body.content(matching: Self.testFileSchema).pair
    diagnostics.append(contentsOf: contentDiagnostics)
    if contentDiagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }

    var result = HCLSpecsuite.TestFile()

    if let typeAttribute = content.attributes["result_type"] {
      let (type, typeDiagnostics) = HCLTypeExpression.typeConstraint(typeAttribute.expression).pair
      diagnostics.append(contentsOf: typeDiagnostics)
      if !typeDiagnostics.hasErrors {
        result.resultType = type
      }
      result.resultTypeRange = typeAttribute.expression.range
    }

    if let resultAttribute = content.attributes["result"] {
      let (value, valueDiagnostics) = resultAttribute.expression.evaluate().pair
      diagnostics.append(contentsOf: valueDiagnostics)
      if !valueDiagnostics.hasErrors {
        do {
          result.result = try value.converted(to: result.resultType)
        } catch {
          diagnostics.append(
            HCLDiagnostic(
              severity: .error, summary: "Invalid result value",
              detail:
                "The result value does not conform to the given result type: \(error).",
              subject: resultAttribute.expression.range))
        }
      }
      result.resultRange = resultAttribute.expression.range
    }

    for block in content.blocks {
      switch block.type {
      case "traversals":
        if result.checksTraversals {
          // A second traversals block.
          diagnostics.append(
            HCLDiagnostic(
              severity: .error, summary: "Duplicate \"traversals\" block",
              detail: "Only one traversals block is expected.", subject: block.typeRange))
          continue
        }
        let (expectTraversals, traversalsDiagnostics) = decodeTraversalsBlock(block).pair
        diagnostics.append(contentsOf: traversalsDiagnostics)
        if !traversalsDiagnostics.hasErrors {
          result.checksTraversals = true
          result.expectedTraversals = expectTraversals
        }

      case "diagnostics":
        if !result.expectedDiagnostics.isEmpty {
          // A second diagnostics block.
          diagnostics.append(
            HCLDiagnostic(
              severity: .error, summary: "Duplicate \"diagnostics\" block",
              detail: "Only one diagnostics block is expected.", subject: block.typeRange))
          continue
        }
        let (expectDiagnostics, diagnosticsDiagnostics) = decodeDiagnosticsBlock(block).pair
        diagnostics.append(contentsOf: diagnosticsDiagnostics)
        result.expectedDiagnostics = expectDiagnostics

      default:
        // The cases above cover the schema.
        preconditionFailure("unsupported block type \"\(block.type)\"")
      }
    }

    if result.result != nil && !result.expectedDiagnostics.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Conflicting spec expectations",
          detail:
            "This test spec includes expected diagnostics, so it may not also include an expected result.",
          subject: content.attributes["result"]!.range))
    }

    return HCLResult(result, diagnostics: diagnostics)
  }

  func decodeTraversalsBlock(_ block: HCLBlock) -> HCLResult<
    [HCLSpecsuite.TestFile.ExpectTraversal]
  > {
    var (content, diagnostics) = block.body.content(matching: Self.testFileTraversalsSchema).pair
    if diagnostics.hasErrors {
      return HCLResult([], diagnostics: diagnostics)
    }

    var result: [HCLSpecsuite.TestFile.ExpectTraversal] = []
    for block in content.blocks {
      // The schema has only one block type.
      let (expectTraversal, expectDiagnostics) = decodeTraversalExpectBlock(block).pair
      diagnostics.append(contentsOf: expectDiagnostics)
      if let expectTraversal {
        result.append(expectTraversal)
      }
    }
    return HCLResult(result, diagnostics: diagnostics)
  }

  func decodeTraversalExpectBlock(_ block: HCLBlock) -> HCLResult<
    HCLSpecsuite.TestFile.ExpectTraversal?
  > {
    var (decoded, diagnostics) = decodeRangeFromBody(block.body).pair
    let range = decoded.content
    let body = decoded.remainder

    let (content, contentDiagnostics) = body.content(matching: Self.testFileTraversalExpectSchema)
      .pair
    diagnostics.append(contentsOf: contentDiagnostics)
    if contentDiagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }

    let referenceAttribute = content.attributes["ref"]!
    let traversal: HCLTraversal
    do {
      traversal = try referenceAttribute.expression.requireStaticTraversal()
    } catch {
      return HCLResult(nil, diagnostics: diagnostics + error)
    }

    return HCLResult(
      HCLSpecsuite.TestFile.ExpectTraversal(
        traversal: traversal, range: range, declRange: block.definitionRange),
      diagnostics: diagnostics)
  }

  func decodeDiagnosticsBlock(_ block: HCLBlock) -> HCLResult<
    [HCLSpecsuite.TestFile.ExpectDiagnostic]
  > {
    var (content, diagnostics) = block.body.content(matching: Self.testFileDiagnosticsSchema).pair
    if diagnostics.hasErrors {
      return HCLResult([], diagnostics: diagnostics)
    }

    if content.blocks.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Empty diagnostics block",
          detail:
            "If a diagnostics block is present, at least one expectation statement (\"error\" or \"warning\" block) must be included.",
          subject: block.typeRange))
      return HCLResult([], diagnostics: diagnostics)
    }

    var result: [HCLSpecsuite.TestFile.ExpectDiagnostic] = []
    for block in content.blocks {
      let (decoded, rangeDiagnostics) = decodeRangeFromBody(block.body).pair
      let range = decoded.content
      let remain = decoded.remainder
      diagnostics.append(contentsOf: rangeDiagnostics)
      if diagnostics.hasErrors {
        continue
      }

      // The block has nothing but the range.
      let (_, remainDiagnostics) = remain.content(matching: HCLBodySchema()).pair
      diagnostics.append(contentsOf: remainDiagnostics)

      let severity: HCLDiagnosticSeverity
      switch block.type {
      case "error": severity = .error
      case "warning": severity = .warning
      default: preconditionFailure("unsupported block type \"\(block.type)\"")
      }

      result.append(
        HCLSpecsuite.TestFile.ExpectDiagnostic(
          severity: severity, range: range, declRange: block.typeRange))
    }
    return HCLResult(result, diagnostics: diagnostics)
  }

  func decodePosFromBody(_ body: any HCLBody) -> HCLResult<HCLPosition> {
    var line = 0
    var column = 0
    var byte = 0
    let (content, contentDiagnostics) = body.content(matching: Self.testFilePosSchema).pair
    var diagnostics = contentDiagnostics

    func decode(_ name: String, _ summary: String, _ what: String, into field: inout Int) {
      guard let attribute = content.attributes[name] else { return }
      let (value, valueDiagnostics) = attribute.expression.evaluate().pair
      diagnostics.append(contentsOf: valueDiagnostics)
      if valueDiagnostics.hasErrors { return }
      do {
        field = try CtyValueDecoder().decode(Int.self, from: value)
      } catch {
        diagnostics.append(
          HCLDiagnostic(
            severity: .error, summary: summary,
            detail: "The \(what) must be an integer: \(error)",
            subject: attribute.expression.range))
      }
    }

    decode("line", "Invalid line number", "line number", into: &line)
    decode("column", "Invalid column number", "column number", into: &column)
    decode("byte", "Invalid byte position", "byte position", into: &byte)
    return HCLResult(HCLPosition(line: line, column: column, byte: byte), diagnostics: diagnostics)
  }

  /// The range of the `from` and `to` blocks of the body, and the rest of
  /// the body. The filename is not set: it is the input file of the test.
  func decodeRangeFromBody(_ body: any HCLBody) -> HCLResult<HCLPartial<HCLRange>> {
    var (partial, diagnostics) = body.partialContent(matching: Self.testFileRangeSchema).pair
    let rangeContent = partial.content
    let remain = partial.remainder

    var start = HCLPosition(line: 0, column: 0, byte: 0)
    var end = HCLPosition(line: 0, column: 0, byte: 0)
    for block in rangeContent.blocks {
      switch block.type {
      case "from":
        let (position, positionDiagnostics) = decodePosFromBody(block.body).pair
        start = position
        diagnostics.append(contentsOf: positionDiagnostics)
      case "to":
        let (position, positionDiagnostics) = decodePosFromBody(block.body).pair
        end = position
        diagnostics.append(contentsOf: positionDiagnostics)
      default:
        preconditionFailure("unsupported block type \"\(block.type)\"")
      }
    }
    return HCLResult(
      HCLPartial(content: HCLRange(start: start, end: end), remainder: remain),
      diagnostics: diagnostics)
  }

  static let testFileSchema = HCLBodySchema(
    attributes: [HCLAttributeSchema(name: "result"), HCLAttributeSchema(name: "result_type")],
    blocks: [HCLBlockHeaderSchema(type: "traversals"), HCLBlockHeaderSchema(type: "diagnostics")])

  static let testFileTraversalsSchema = HCLBodySchema(
    blocks: [HCLBlockHeaderSchema(type: "expect")])

  static let testFileTraversalExpectSchema = HCLBodySchema(
    attributes: [HCLAttributeSchema(name: "ref", isRequired: true)],
    blocks: [HCLBlockHeaderSchema(type: "range")])

  static let testFileDiagnosticsSchema = HCLBodySchema(
    blocks: [HCLBlockHeaderSchema(type: "error"), HCLBlockHeaderSchema(type: "warning")])

  static let testFileRangeSchema = HCLBodySchema(
    blocks: [HCLBlockHeaderSchema(type: "from"), HCLBlockHeaderSchema(type: "to")])

  static let testFilePosSchema = HCLBodySchema(
    attributes: [
      HCLAttributeSchema(name: "line", isRequired: true),
      HCLAttributeSchema(name: "column", isRequired: true),
      HCLAttributeSchema(name: "byte", isRequired: true),
    ])
}
