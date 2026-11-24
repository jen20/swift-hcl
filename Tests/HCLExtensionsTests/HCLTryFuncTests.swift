import Cty
import HCL
import HCLExtensions
import Testing

/// Evaluates the expression with the variables and one function.
private func evaluate(
  _ source: String, _ variables: [String: CtyValue]?, _ name: String, _ function: CtyFunction
) -> HCLResult<CtyValue> {
  let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
    Array(source.utf8), filename: "test.hcl", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(!parseDiagnostics.hasErrors, "unexpected problems: \(parseDiagnostics)")
  return expression.evaluate(
    in: HCLEvaluationContext(variables: variables, functions: [name: function]))
}

@Suite struct HCLTryFuncTests {
  static let tryTests: [(String, String, [String: CtyValue]?, CtyValue, String)] = try! [
    ("one argument succeeds", "try(1)", nil, .number(1), ""),
    (
      "one marked argument succeeds", "try(sensitive)",
      ["sensitive": CtyValue.string("secret").marked("porpoise")],
      CtyValue.string("secret").marked("porpoise"), ""
    ),
    ("two arguments, first succeeds", "try(1, 2)", nil, .number(1), ""),
    ("two arguments, first fails", "try(nope, 2)", nil, .number(2), ""),
    (
      "two arguments, first depends on unknowns", "try(unknown, 2)",
      ["unknown": .unknown(.number)],
      // can't proceed until first argument is known
      .dynamic, ""
    ),
    (
      "two arguments, first succeeds and second depends on unknowns", "try(1, unknown)",
      ["unknown": .unknown(.number)],
      // we know 1st succeeds, so it doesn't matter that 2nd is unknown
      .number(1), ""
    ),
    (
      "two arguments, first depends on unknowns deeply", "try(has_unknowns, 2)",
      ["has_unknowns": .list([.unknown(.bool)])],
      // can't proceed until first argument is wholly known
      .dynamic, ""
    ),
    (
      "two arguments, first traverses through an unkown", "try(unknown.baz, 2)",
      ["unknown": .unknown(.map(.string))],
      // can't proceed until first argument is wholly known
      .dynamic, ""
    ),
    (
      "two arguments, both marked, first succeeds", "try(sensitive, other)",
      [
        "sensitive": CtyValue.string("secret").marked("porpoise"),
        "other": CtyValue.string("that").marked("a"),
      ],
      CtyValue.string("secret").marked("porpoise"), ""
    ),
    (
      "two arguments, both marked, second succeeds", "try(sensitive, other)",
      ["other": CtyValue.string("that").marked("a")],
      CtyValue.string("that").marked("a"), ""
    ),
    (
      "two arguments, result is element of marked list ", "try(sensitive[0], other)",
      [
        "sensitive": CtyValue.list([.string("list"), .string("of "), .string("secrets")])
          .marked("secret"),
        "other": .string("not"),
      ],
      CtyValue.string("list").marked("secret"), ""
    ),
    (
      // this expression contains an unknown, but will always return in "bar"
      "nested known expression from unknown", #"try({u: false ? unknown : "bar"}, other)"#,
      ["unknown": .unknown(.string), "other": .map(["v": .string("oops")])],
      .object(["u": .string("bar")]), ""
    ),
    (
      // unknown and other have identical types, but we must return a dynamic
      // value since v could change within the final result value after the
      // first argument becomes known.
      "nested index op on unknown", #"try({u: unknown["foo"], v: "orig"}, other)"#,
      [
        "unknown": .unknown(.map(.string)),
        "other": .map(["u": .string("oops"), "v": .string("oops")]),
      ],
      .dynamic, ""
    ),
    (
      "three arguments, all fail", "try(this, that, this_thing_in_particular)", nil,
      .number(2),
      """
      test.hcl:1,1-5: Error in function call; Call to function "try" failed: no expression succeeded:
      - Variables not allowed (at test.hcl:1,5-9)
        Variables may not be used here.
      - Variables not allowed (at test.hcl:1,11-15)
        Variables may not be used here.
      - Variables not allowed (at test.hcl:1,17-41)
        Variables may not be used here.

      At least one expression must produce a successful result.
      """
    ),
    (
      "no arguments", "try()", nil, .dynamic,
      #"test.hcl:1,1-5: Error in function call; Call to function "try" failed: at least one argument is required."#
    ),
  ]

  @Test("TestTryFunc", arguments: tryTests)
  func tryFunc(
    name: String, source: String, variables: [String: CtyValue]?, want: CtyValue,
    wantError: String
  ) {
    let (got, diagnostics) = evaluate(source, variables, "try", .try).pair
    if !diagnostics.isEmpty {
      if wantError.isEmpty {
        Issue.record("unexpected error\ngot:  \(diagnostics)\nwant: <nil>")
      } else {
        #expect(diagnostics.description == wantError)
      }
      return
    }
    #expect(wantError.isEmpty, "wrong error\ngot:  <nil>\nwant: \(wantError)")
    #expect(want == got, "wrong result\ngot:  \(got)\nwant: \(want)")
  }

  static let canTests: [(String, String, [String: CtyValue]?, CtyValue)] = try! [
    ("succeeds", "can(1)", nil, .true),
    ("fails", "can(nope)", nil, .false),
    ("simple unknown", "can(unknown)", ["unknown": .unknown(.number)], .unknown(.bool)),
    (
      "traversal through unknown", "can(unknown.foo)",
      ["unknown": .unknown(.map(.number))], .unknown(.bool)
    ),
    (
      "deep unknown", "can(has_unknown)",
      ["has_unknown": .list([.unknown(.bool)])], .unknown(.bool)
    ),
  ]

  @Test("TestCanFunc", arguments: canTests)
  func canFunc(name: String, source: String, variables: [String: CtyValue]?, want: CtyValue) {
    let (got, diagnostics) = evaluate(source, variables, "can", .can).pair
    #expect(diagnostics.isEmpty, "unexpected error\ngot:  \(diagnostics)\nwant: <nil>")
    #expect(want == got, "wrong result\ngot:  \(got)\nwant: \(want)")
  }
}
