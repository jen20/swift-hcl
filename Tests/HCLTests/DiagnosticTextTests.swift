import Cty
import HCL
import Testing

private let source = """
  foo = 1
  bar = 2
  baz = 3
  block "party" {
    pizza = "cheese"
  }

  """

/// An empty body that describes every place in the same way.
private struct DescribedBody: HCLBody {
  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    HCLResult(HCLBodyContent())
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    HCLResult(HCLPartial(content: HCLBodyContent(), remainder: self))
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> { HCLResult([:]) }

  var missingItemRange: HCLRange { HCLRange.unknown }

  func contextDescription(at offset: Int) -> String? { "hardcoded-context" }
}

/// An expression that only has variables.
struct TestExpression: HCLExpression {
  var variables: [HCLTraversal] = []
  func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    HCLResult(.dynamic)
  }
  var range: HCLRange { HCLRange.unknown }
  var startRange: HCLRange { HCLRange.unknown }
}

private func range(
  _ startByte: Int, _ startLine: Int, _ startColumn: Int,
  _ endByte: Int, _ endLine: Int, _ endColumn: Int
) -> HCLRange {
  HCLRange(
    start: HCLPosition(line: startLine, column: startColumn, byte: startByte),
    end: HCLPosition(line: endLine, column: endColumn, byte: endByte)
  )
}

private func evaluationContext() -> HCLEvaluationContext {
  HCLEvaluationContext(variables: ["foo": .string("foo value")]).makeChild(variables: [
    "bar": .object(["baz": .emptyList(of: .string)]),
    "boz": .number(5),
    "marked": CtyValue.string("marked").marked("x"),
    "null": .null(.string),
    "unknown": .unknown(.string),
    "unused": .true,
  ])
}

private let cases: [(HCLDiagnostic, String)] = [
  (
    HCLDiagnostic(
      severity: .error,
      summary: "Splines not reticulated",
      detail: "All splines must be pre-reticulated.",
      subject: range(0, 1, 1, 3, 1, 4)
    ),
    """
    Error: Splines not reticulated

      on  line 1, in hardcoded-context:
       1: foo = 1

    All splines must be pre-reticulated.


    """
  ),
  (
    HCLDiagnostic(
      severity: .error,
      summary: "Unsupported attribute",
      detail: #""baz" is not a supported top-level attribute. Did you mean "bam"?"#,
      subject: range(16, 3, 1, 19, 3, 4)
    ),
    """
    Error: Unsupported attribute

      on  line 3, in hardcoded-context:
       3: baz = 3

    "baz" is not a supported top-level
    attribute. Did you mean "bam"?


    """
  ),
  (
    // A context of more than one line.
    HCLDiagnostic(
      severity: .error,
      summary: "Unsupported attribute",
      detail: #""pizza" is not a supported attribute. Did you mean "pizzetta"?"#,
      subject: range(42, 5, 3, 47, 5, 8),
      context: range(24, 4, 1, 60, 6, 2)
    ),
    """
    Error: Unsupported attribute

      on  line 5, in hardcoded-context:
       4: block "party" {
       5:   pizza = "cheese"
       6: }

    "pizza" is not a supported attribute.
    Did you mean "pizzetta"?


    """
  ),
  (
    HCLDiagnostic(
      severity: .error,
      summary: "Test of including relevant variable values",
      detail: "This diagnostic includes an expression and an evalcontext.",
      subject: range(42, 5, 3, 47, 5, 8),
      expression: TestExpression(variables: [
        HCLTraversal("foo"),
        HCLTraversal("bar", path: [.attribute("baz")]),
        HCLTraversal("missing"),
        HCLTraversal("boz"),
        HCLTraversal("marked"),
        HCLTraversal("null"),
        HCLTraversal("unknown"),
      ]),
      evaluationContext: evaluationContext()
    ),
    """
    Error: Test of including relevant variable values

      on  line 5, in hardcoded-context:
       5:   pizza = "cheese"

    with bar.baz as empty list of string,
         boz as 5,
         foo as "foo value",
         null set to null.

    This diagnostic includes an expression
    and an evalcontext.


    """
  ),
]

private let files = [
  "": HCLFile(body: DescribedBody(), bytes: Array(source.utf8))
]

@Suite struct DiagnosticTextTests {
  @Test("TestDiagnosticTextWriter", arguments: cases.indices)
  func diagnosticTextWriter(index: Int) {
    let (diagnostic, want) = cases[index]
    let writer = HCLDiagnosticTextWriter(files: files, width: 40)
    #expect(writer.text(for: [diagnostic]) == want)
  }

  // Color codes, a warning, an empty subject range, a file with
  // no source, and no wrapping. The expected texts are those of Go HCL.
  // As strings, "e\u{301}" comes before "z". By bytes, it comes before "f"
  // and "\u{e9}" comes after "z".
  @Test func variablesAreInTheOrderOfTheirBytes() {
    let names = ["\u{e9}", "z", "f", "e\u{301}x"]
    let diagnostic = HCLDiagnostic.error(
      "Broken", detail: "", subject: range(0, 1, 1, 3, 1, 4),
      expression: TestExpression(variables: names.map { HCLTraversal($0) }),
      evaluationContext: HCLEvaluationContext(
        variables: Dictionary(uniqueKeysWithValues: names.map { ($0, CtyValue.true) })))
    let text = HCLDiagnosticTextWriter(files: files).text(for: [diagnostic])
    let shown = text.split(separator: "\n").filter { $0.contains(" as true") }.map {
      Array($0.drop(while: { $0 == " " }).utf8)
    }
    let want = ["with e\u{301}x as true,", "f as true,", "z as true,", "\u{e9} as true."]
    #expect(shown == want.map { Array($0.utf8) })
  }

  @Test func colorAndMissingSource() {
    let writer = HCLDiagnosticTextWriter(files: files, usesColor: true)
    let text = writer.text(for: [
      HCLDiagnostic(
        severity: .warning, summary: "Empty",
        detail: "A detail that is longer than forty characters.",
        subject: range(4, 1, 5, 4, 1, 5)),
      HCLDiagnostic(
        severity: .error, summary: "Elsewhere", subject: HCLRange(filename: "other.hcl")),
    ])
    #expect(
      text == """
        \u{1b}[33mWarning\u{1b}[0m: Empty

          on  line 1, in hardcoded-context:
           1: foo \u{1b}[1;4m=\u{1b}[0m 1

        A detail that is longer than forty characters.

        \u{1b}[31mError\u{1b}[0m: Elsewhere

          on other.hcl line 0:
          (source code not available)


        """)
  }
}
