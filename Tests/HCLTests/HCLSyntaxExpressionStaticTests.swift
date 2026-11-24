import Cty
import HCL
import TestSupport
import Testing

private func parse(_ source: String) -> HCLResult<any HCLSyntax.Expression> {
  HCLSyntax.parseExpression(
    Array(source.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0))
}

@Test("TestTraversalStatic")
func traversalStatic() {
  let (expression, parseDiagnostics) = parse("a.b.c").pair
  let (got, diagnostics) = result(try expression.requireStaticTraversal())
  let all = parseDiagnostics + diagnostics
  #expect(all.isEmpty, "\(all)")
  let want: HCLTraversal = HCLTraversal(
    "a",
    range: HCLRange(
      start: HCLPosition(line: 1, column: 1, byte: 0),
      end: HCLPosition(line: 1, column: 2, byte: 1)),
    path: [
      .attribute(
        "b",
        range: HCLRange(
          start: HCLPosition(line: 1, column: 2, byte: 1),
          end: HCLPosition(line: 1, column: 4, byte: 3))),
      .attribute(
        "c",
        range: HCLRange(
          start: HCLPosition(line: 1, column: 4, byte: 3),
          end: HCLPosition(line: 1, column: 6, byte: 5))),
    ])
  #expect(got == want)
}

@Test("TestTupleStatic")
func tupleStatic() throws {
  let (expression, parseDiagnostics) = parse("[true, false]").pair
  let (expressions, diagnostics) = result(try expression.requireStaticElements())
  let all = parseDiagnostics + diagnostics
  try #require(all.isEmpty, "\(all)")
  let list = try #require(expressions)
  try #require(list.count == 2)
  var got: [CtyValue] = []
  for item in list {
    let (value, valueDiagnostics) = item.evaluate().pair
    try #require(valueDiagnostics.isEmpty, "\(valueDiagnostics)")
    got.append(value)
  }
  #expect(got == [.true, .false])
}

@Test("TestMapStatic")
func mapStatic() throws {
  let (expression, parseDiagnostics) = parse(#"{"foo":true,"bar":false}"#).pair
  let (pairs, diagnostics) = result(try expression.requireStaticPairs())
  let all = parseDiagnostics + diagnostics
  try #require(all.isEmpty, "\(all)")
  let items = try #require(pairs)
  try #require(items.count == 2)
  var got: [String: CtyValue] = [:]
  for item in items {
    let (key, keyDiagnostics) = item.key.evaluate().pair
    let (value, valueDiagnostics) = item.value.evaluate().pair
    let itemDiagnostics = keyDiagnostics + valueDiagnostics
    try #require(itemDiagnostics.isEmpty, "\(itemDiagnostics)")
    got[key.stringValue] = value
  }
  #expect(got == ["foo": .true, "bar": .false])
}

// Checked against Go HCL: the static call of a native call, the
// keywords of object keys, and that `unwrapped` does not look
// through an object key.
@Test func staticAnalysisOfNativeSyntax() throws {
  let (call, callDiagnostics) = result(try parse("f(a, b)").value.requireStaticCall())
  #expect(callDiagnostics.isEmpty)
  let staticCall = try #require(call)
  #expect(staticCall.name == "f")
  #expect(staticCall.arguments.count == 2)
  #expect(
    staticCall.nameRange
      == HCLRange(
        start: HCLPosition(line: 1, column: 1, byte: 0),
        end: HCLPosition(line: 1, column: 2, byte: 1)))
  #expect(
    staticCall.argumentsRange
      == HCLRange(
        start: HCLPosition(line: 1, column: 2, byte: 1),
        end: HCLPosition(line: 1, column: 8, byte: 7)))

  let pairs = try parse("{(a) = 1, b = 2, null = 3}").value.requireStaticPairs()
  #expect(pairs.map(\.key.staticKeyword) == [nil, "b", "null"])

  let key = HCLSyntax.ObjectConstructorKeyExpression(
    wrapped: HCLSyntax.TupleConstructorExpression(expressions: []))
  #expect(key.unwrapped as? HCLSyntax.ObjectConstructorKeyExpression === key)
  #expect(throws: HCLDiagnostics.self) { try key.requireStaticElements() }

  let (_, notCall) = result(try parse("a").value.requireStaticCall())
  #expect(notCall.map(\.detail) == ["A static function call is required."])
}
