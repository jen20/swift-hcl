// Tests of the invalid declarations of userfunc, of the remaining body and
// of the context function.

import Cty
import HCL
import HCLExtensions
import Synchronization
import Testing

private func decode(
  _ source: String, context: @escaping @Sendable () -> HCLEvaluationContext? = { nil }
) -> HCLResult<HCLPartial<[String: CtyFunction]>> {
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
    Array(source.utf8), filename: "config"
  ).pair
  #expect(parseDiagnostics.isEmpty)
  return file.body.decodeUserFunctions(blockType: "fn", context: context)
}

private func call(_ source: String, _ functions: [String: CtyFunction]) -> HCLResult<CtyValue> {
  let (expression, _) = HCLSyntax.parseExpression(Array(source.utf8), filename: "call").pair
  return expression.evaluate(in: HCLEvaluationContext(functions: functions))
}

@Suite struct HCLUserFuncExtraTests {
  @Test func invalidParamElement() {
    let (decoded, diagnostics) = decode(
      """
      fn "bad" {
        params = ["name"]
        result = 1
      }
      fn "good" {
        params = []
        result = 2
      }
      """
    ).pair
    let functions = decoded.content
    #expect(Array(functions.keys) == ["good"])
    #expect(diagnostics.map(\.summary) == ["Invalid param element"])
    #expect(diagnostics.first?.detail == "Each parameter name must be an identifier.")
    #expect(diagnostics.first?.subject?.description == "config:2,13-19")
  }

  @Test func invalidVariadicParam() {
    let (decoded, diagnostics) = decode(
      """
      fn "bad" {
        params = []
        variadic_param = "args"
        result = 1
      }
      """
    ).pair
    let functions = decoded.content
    #expect(functions.isEmpty)
    #expect(diagnostics.map(\.summary) == ["Invalid variadic_param"])
    #expect(diagnostics.first?.subject?.description == "config:3,20-26")
  }

  @Test func paramsNotAList() {
    let (decoded, diagnostics) = decode(
      """
      fn "bad" {
        params = 1
        result = 1
      }
      """
    ).pair
    let functions = decoded.content
    #expect(functions.isEmpty)
    #expect(diagnostics.map(\.summary) == ["Invalid expression"])
  }

  @Test func remainHasTheOtherContent() {
    let (decoded, diagnostics) = decode(
      """
      x = 1
      fn "one" {
        params = []
        result = 1
      }
      """
    ).pair
    let functions = decoded.content
    let remain = decoded.remainder
    #expect(diagnostics.isEmpty)
    #expect(Array(functions.keys) == ["one"])
    #expect(Array(remain.attributesOnly().value.keys) == ["x"])
  }

  @Test func resultErrorIsItsDiagnostics() throws {
    let functions = decode(
      """
      fn "missing" {
        params = []
        result = nope
      }
      """
    ).value.content
    #expect(throws: HCLDiagnostics.self) { try functions["missing"]!.call([]) }
    let (value, diagnostics) = call("missing()", functions).pair
    #expect(value == .dynamic)
    #expect(diagnostics.map(\.summary) == ["Error in function call"])
  }

  @Test func contextFunctionIsCalledUntilItGivesAContext() {
    // The context function gives nil on its first call, then a context.
    let calls = Mutex(0)
    let functions = decode(
      """
      fn "f" {
        params = []
        result = upvalue
      }
      """,
      context: {
        let count = calls.withLock { count in
          count += 1
          return count
        }
        return count == 1 ? nil : HCLEvaluationContext(variables: ["upvalue": .number(count)])
      }
    ).value.content
    // The cty call evaluates the result twice: once for the type and once
    // for the value. The first evaluation has no context.
    #expect(call("f()", functions).value == .dynamic)
    #expect(call("f()", functions).value == .number(2))
    #expect(call("f()", functions).value == .number(2))
    #expect(calls.withLock { $0 } == 2)
  }
}
