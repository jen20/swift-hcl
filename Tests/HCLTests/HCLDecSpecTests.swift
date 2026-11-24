import Cty
import HCL
import TestSupport
import Testing

private func parse(_ config: String) -> HCLFile {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(
    Array(config.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(!diagnostics.hasErrors)
  return file
}

@Suite("TestDefaultSpec") struct DefaultSpecTests {
  let file = parse("\nfoo = fooval\nbar = barval\n")
  let spec = HCLSpec.attribute("foo", as: .string).defaulting(to: .attribute("bar", as: .string))

  @Test("primary set") func primarySet() {
    let wantVariables: [HCLTraversal] = [
      HCLTraversal(
        "fooval",
        range: HCLRange(
          start: HCLPosition(line: 2, column: 7, byte: 7),
          end: HCLPosition(line: 2, column: 13, byte: 13)
        )),
      HCLTraversal(
        "barval",
        range: HCLRange(
          start: HCLPosition(line: 3, column: 7, byte: 20),
          end: HCLPosition(line: 3, column: 13, byte: 26))),
    ]
    #expect(spec.variables(in: file.body) == wantVariables)

    let context = HCLEvaluationContext(variables: [
      "fooval": .string("foo value"), "barval": .string("bar value"),
    ])
    let (got, diagnostics) = spec.decode(file.body, in: context).pair
    #expect(diagnostics.isEmpty)
    #expect(got == .string("foo value"))
  }

  @Test("primary not set") func primaryNotSet() {
    let context = HCLEvaluationContext(variables: [
      "fooval": .null(.string), "barval": .string("bar value"),
    ])
    let (got, diagnostics) = spec.decode(file.body, in: context).pair
    #expect(diagnostics.isEmpty)
    #expect(got == .string("bar value"))
  }
}

private let validateRanges: [(String, HCLRange?)] = [
  ("without_range", nil),
  (
    "with_range",
    HCLRange(
      filename: "foobar", start: HCLPosition(line: 99, column: 99, byte: 0),
      end: HCLPosition(line: 999, column: 999, byte: 0))
  ),
]

@Test("TestValidateFuncSpec", arguments: validateRanges.map { $0 })
private func validateFuncSpec(_ name: String, _ expectRange: HCLRange?) throws {
  let file = parse("\nfoo = \"invalid\"\n")
  let spec = HCLSpec.attribute("foo", as: .string).validated { value in
    if value != .string("invalid") {
      return [
        HCLDiagnostic(
          severity: .error, summary: "incorrect value",
          detail: "invalid value passed in: \(goText(value))")
      ]
    }
    return [
      HCLDiagnostic(
        severity: .warning, summary: "OK", detail: "validation called correctly",
        subject: expectRange)
    ]
  }

  let (_, diagnostics) = spec.decode(file.body).pair
  try #require(diagnostics.count == 1, "\(diagnostics)")
  #expect(diagnostics[0].severity == .warning)
  #expect(diagnostics[0].summary == "OK")
  #expect(diagnostics[0].detail == "validation called correctly")
  if let expectRange {
    #expect(diagnostics[0].subject == expectRange)
  } else {
    #expect(diagnostics[0].subject != nil)
  }
}

@Test("TestRefineValueSpec") func refineValueSpec() {
  let file = parse(
    """

    foo = "hello"
    bar = unk
    dyn = dyn
    marked = mark(unk)

    """)

  func attrSpec(_ name: String) -> HCLSpec {
    // A RefineValueSpec should wrap a ValidateSpec that rejects the
    // values that the refinement does not allow: here, null values.
    .attribute(name, as: .string, isRequired: true).validated { value in
      value.isNull
        ? [
          HCLDiagnostic(
            severity: .error, summary: "Cannot be null", detail: "Argument is required.")
        ] : []
    }.refined { $0.excludeNull() }
  }
  let spec: HCLSpec = [
    "foo": attrSpec("foo"), "bar": attrSpec("bar"), "dyn": attrSpec("dyn"),
    "marked": attrSpec("marked"),
  ]

  let mark = CtyFunction(
    parameters: [
      CtyFunction.Parameter(
        name: "v", type: .dynamic, accepting: [.null, .unknown, .dynamicType, .marks])
    ],
    returning: { arguments in arguments[0].type },
    implementation: { arguments, _ in arguments[0].marked("boop") })

  let (got, diagnostics) = spec.decode(
    file.body,
    in: HCLEvaluationContext(
      variables: ["unk": .unknown(.string), "dyn": .dynamic], functions: ["mark": mark])
  ).pair
  #expect(!diagnostics.hasErrors, "\(diagnostics)")

  let want = CtyValue.object([
    // A known value is unchanged, but the refinement still checks that
    // it is not null.
    "foo": .string("hello"),
    // An unknown value is refined as not null.
    "bar": CtyValue.unknown(.string).refinedAsNotNull(),
    // The dynamic value converts to an unknown string first, and is then
    // refined.
    "dyn": CtyValue.unknown(.string).refinedAsNotNull(),
    // The mark stays with the refinement.
    "marked": CtyValue.unknown(.string).refinedAsNotNull().marked("boop"),
  ])
  #expect(got == want, "got: \(got.debugDescription)")
}
