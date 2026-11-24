import Cty
import HCL
import Testing

/// An expression that gives a fixed value.
struct FixedExpression: HCLExpression {
  var fixedValue: CtyValue
  func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    HCLResult(fixedValue)
  }
  var variables: [HCLTraversal] { [] }
  var range: HCLRange { HCLRange.unknown }
  var startRange: HCLRange { HCLRange.unknown }
}

/// Decodes the value into a value of type `V`, and checks the result and
/// the number of diagnostics. `want` is `nil` for a value that does not
/// fit.
private func decodeExpressionCase<V: Decodable & Equatable & Sendable>(
  _ value: CtyValue, _ type: V.Type, _ want: V?, _ diagnosticCount: Int
) -> @Sendable () -> Void {
  {
    let (got, diagnostics) = HCLDecoder().decode(V.self, from: FixedExpression(fixedValue: value))
      .pair
    #expect(diagnostics.count == diagnosticCount, "\(diagnostics)")
    #expect(got == want)
  }
}

private let decodeExpressionCases: [@Sendable () -> Void] = try! [
  decodeExpressionCase(.string("hello"), String.self, "hello", 0),
  decodeExpressionCase(.string("hello"), CtyValue.self, .string("hello"), 0),
  decodeExpressionCase(.number(2), String.self, "2", 0),
  decodeExpressionCase(.string("true"), Bool.self, true, 0),
  // A null value is not allowed.
  decodeExpressionCase(.null(.string), String.self, nil, 1),
  // The value must be known.
  decodeExpressionCase(.unknown(.string), String.self, nil, 1),
  // A bool is required.
  decodeExpressionCase(.list([.true]), Bool.self, nil, 1),
]

@Test("TestDecodeExpression", arguments: decodeExpressionCases.indices)
func decodeExpression(index: Int) {
  decodeExpressionCases[index]()
}

@Test(
  "decodeExpression gives the diagnostic of Go HCL for an unsuitable value")
func decodeExpressionDiagnostic() {
  let range = HCLRange(
    filename: "test.hcl", start: HCLPosition(line: 1, column: 5, byte: 4),
    end: HCLPosition(line: 1, column: 9, byte: 8))
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
    Array("a = true\n".utf8), filename: "test.hcl"
  ).pair
  #expect(parseDiagnostics.isEmpty)
  let (attributes, _) = file.body.attributesOnly().pair
  let (got, diagnostics) = HCLDecoder().decode(Int.self, from: attributes["a"]!.expression).pair
  #expect(diagnostics.count == 1)
  #expect(diagnostics.first?.summary == "Unsuitable value type")
  #expect(diagnostics.first?.detail == "Unsuitable value: number required, but have bool")
  #expect(diagnostics.first?.subject == range)
  #expect(diagnostics.first?.context == range)
  #expect(got == nil)
}
