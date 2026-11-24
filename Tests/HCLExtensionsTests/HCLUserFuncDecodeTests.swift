// The tests call the public HCLBody.decodeUserFunctions(blockType:context:).

import Cty
import HCL
import HCLExtensions
import Testing

@Suite struct HCLUserFuncDecodeTests {
  static let tests: [(String, String, HCLEvaluationContext?, CtyValue, Int)] = [
    (
      """

      function "greet" {
        params = [name]
        result = "Hello, ${name}."
      }

      """,
      #"greet("Ermintrude")"#, nil, .string("Hello, Ermintrude."), 0
    ),
    (
      """

      function "greet" {
        params = [name]
        result = "Hello, ${name}."
      }

      """,
      "greet()", nil, .dynamic,
      1  // missing value for "name"
    ),
    (
      """

      function "greet" {
        params = [name]
        result = "Hello, ${name}."
      }

      """,
      #"greet("Ermintrude", "extra")"#, nil, .dynamic,
      1  // too many arguments
    ),
    (
      """

      function "add" {
        params = [a, b]
        result = a + b
      }

      """,
      "add(1, 5)", nil, .number(6), 0
    ),
    (
      """

      function "argstuple" {
        params = []
        variadic_param = args
        result = args
      }

      """,
      #"argstuple("a", true, 1)"#, nil, .tuple([.string("a"), .true, .number(1)]), 0
    ),
    (
      """

      function "missing_var" {
        params = []
        result = nonexist
      }

      """,
      "missing_var()", nil, .dynamic,
      1  // no variable named "nonexist"
    ),
    (
      """

      function "closure" {
        params = []
        result = upvalue
      }

      """,
      "closure()", HCLEvaluationContext(variables: ["upvalue": .true]), .true, 0
    ),
    (
      """

      function "neg" {
        params = [val]
        result = -val
      }
      function "add" {
        params = [a, b]
        result = a + b
      }

      """,
      "neg(add(1, 3))", nil, .number(-4), 0
    ),
    (
      """

      function "neg" {
        parrams = [val]
        result = -val
      }

      """,
      "null", nil, .null(.dynamic),
      2  // missing attribute "params", and unknown attribute "parrams"
    ),
  ]

  @Test("TestDecodeUserFunctions", arguments: tests.enumerated().map { ($0.offset, $0.element) })
  func decodeUserFunctions(
    index: Int, test: (String, String, HCLEvaluationContext?, CtyValue, Int)
  ) {
    let (source, testExpression, baseContext, want, diagnosticCount) = test
    let start = HCLPosition(line: 1, column: 1, byte: 0)
    let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
      Array(source.utf8), filename: "config", start: start
    ).pair
    var diagnostics = parseDiagnostics

    let (decoded, functionDiagnostics) = file.body.decodeUserFunctions(
      blockType: "function", context: { baseContext }
    ).pair
    let functions = decoded.content
    diagnostics.append(contentsOf: functionDiagnostics)

    let (expression, expressionParseDiagnostics) = HCLSyntax.parseExpression(
      Array(testExpression.utf8), filename: "testexpr", start: start
    ).pair
    diagnostics.append(contentsOf: expressionParseDiagnostics)

    let (got, expressionDiagnostics) = expression.evaluate(
      in: HCLEvaluationContext(functions: functions)
    ).pair
    diagnostics.append(contentsOf: expressionDiagnostics)

    #expect(
      diagnostics.count == diagnosticCount,
      """
      wrong number of diagnostics \(diagnostics.count); want \(diagnosticCount)
      \(diagnostics.map { "- \($0)" }.joined(separator: "\n"))
      """)
    #expect(got == want, "wrong result\ngot:  \(got)\nwant: \(want)")
  }
}
