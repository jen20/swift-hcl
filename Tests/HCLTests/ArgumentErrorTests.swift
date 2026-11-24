// The diagnostics for an error about one argument of a function call.

import Cty
import HCL
import Testing

/// A function with one positional parameter and a variadic one.
private let join = CtyFunction(
  parameters: [.init(name: "first", type: .string)],
  variadicParameter: .init(name: "rest", type: .string),
  returning: .string,
  implementation: { args, _ in .string(args.map(\.stringValue).joined()) })

/// A function that takes any types and gives its arguments to `join`. The
/// evaluator converts an argument to the type of its parameter, so only a
/// call like this one can give an argument of the wrong type.
private let forward = CtyFunction(
  parameters: [.init(name: "first", type: .dynamic)],
  variadicParameter: .init(name: "rest", type: .dynamic),
  returning: .string,
  implementation: { args, _ in try join.call(args) })

/// A function that always gives an error about the argument at the index.
private func failing(at index: Int, isVariadic: Bool) -> CtyFunction {
  CtyFunction(
    parameters: [.init(name: "first", type: .string)],
    variadicParameter: isVariadic ? .init(name: "rest", type: .string) : nil,
    returning: .string,
    implementation: { _, _ in throw CtyFunction.ArgumentError(index: index, message: "bad") })
}

/// The one diagnostic of the evaluation of the source, where `f` is the
/// function.
private func diagnostic(of source: String, _ function: CtyFunction) throws -> HCLDiagnostic {
  let expression = try HCLSyntax.parseExpression(source, filename: "t.hcl").get()
  let diagnostics = expression.evaluate(in: HCLEvaluationContext(functions: ["f": function]))
    .diagnostics
  #expect(diagnostics.count == 1)
  return try #require(diagnostics.first)
}

@Suite struct ArgumentErrorTests {
  @Test(
    "An error names the parameter and the range of its argument",
    arguments: [
      (#"f(null, "b", "c")"#, "first", "t.hcl:1,3-7"),
      (#"f("a", null, "c")"#, "rest", "t.hcl:1,8-12"),
      (#"f("a", "b", null)"#, "rest", "t.hcl:1,13-17"),
      (#"f(["a", "b", null]...)"#, "rest", "t.hcl:1,3-19"),
    ])
  func nullArgument(source: String, parameter: String, range: String) throws {
    let diagnostic = try diagnostic(of: source, join)
    #expect(diagnostic.summary == "Invalid function argument")
    #expect(
      diagnostic.detail
        == "Invalid value for \"\(parameter)\" parameter: argument must not be null.")
    #expect(diagnostic.subject?.description == range)
  }

  @Test(
    "A wrong type names the parameter and the range of its argument",
    arguments: [
      (#"f(true, "b", "c")"#, "first", "t.hcl:1,3-7"),
      (#"f("a", true, "c")"#, "rest", "t.hcl:1,8-12"),
      (#"f("a", "b", true)"#, "rest", "t.hcl:1,13-17"),
    ])
  func wrongType(source: String, parameter: String, range: String) throws {
    let diagnostic = try diagnostic(of: source, forward)
    #expect(diagnostic.summary == "Invalid function argument")
    #expect(diagnostic.detail.hasPrefix("Invalid value for \"\(parameter)\" parameter: "))
    #expect(diagnostic.subject?.description == range)
  }

  @Test(
    "An index that the call does not have gives the range of the call",
    arguments: [
      (-1, false, "Error in function call"), (Int.min, true, "Error in function call"),
      (1, false, "Error in function call"), (Int.max, false, "Error in function call"),
      (1, true, "Invalid function argument"), (Int.max, true, "Invalid function argument"),
    ])
  func indexOutOfRange(index: Int, isVariadic: Bool, summary: String) throws {
    let diagnostic = try diagnostic(of: #"f("a")"#, failing(at: index, isVariadic: isVariadic))
    #expect(diagnostic.summary == summary)
    #expect(diagnostic.detail.contains("bad"))
    #expect(diagnostic.expression is HCLSyntax.FunctionCallExpression)
  }
}
