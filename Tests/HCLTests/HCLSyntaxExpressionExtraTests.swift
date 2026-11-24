// The diagnostics and the evaluation contexts of operators,
// conditionals, function calls, collections, for expressions and splats.

import Cty
import CtyStdlib
import HCL
import Testing

private func evaluate(
  _ source: String, _ context: HCLEvaluationContext?
) -> HCLResult<CtyValue> {
  let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
    Array(source.utf8), filename: "test.hcl"
  ).pair
  #expect(parseDiagnostics.isEmpty, "\(parseDiagnostics)")
  return expression.evaluate(in: context)
}

private func details(_ source: String, _ context: HCLEvaluationContext?) -> [String] {
  evaluate(source, context).diagnostics.map(\.detail)
}

@Suite struct HCLSyntaxExpressionExtraTests {
  @Test func functionsOfTheContextAndItsParents() {
    let parent = HCLEvaluationContext(
      variables: ["s": .string("Ab")], functions: ["f": CtyFunction.upper, "g": CtyFunction.lower])
    let child = parent.makeChild(functions: ["f": CtyFunction.lower])

    // A function of the child hides one of the parent with the same name.
    #expect(evaluate("f(s)", child).value == .string("ab"))
    #expect(evaluate("g(s)", child).value == .string("ab"))
    #expect(evaluate("f(s)", parent).value == .string("AB"))

    // A child with no functions of its own looks in its parent.
    #expect(evaluate("f(s)", parent.makeChild()).value == .string("AB"))
  }

  @Test(
    "A flush heredoc with CRLF line endings trims the same prefix as with LF",
    arguments: [
      ("<<-EOT\r\n    a\r\n      b\r\n    EOT\r\n", "a\r\n  b\r\n"),
      ("<<-EOT\r\n    a\r\n\r\n      b\r\n    EOT\r\n", "a\r\n\r\n  b\r\n"),
      ("<<-EOT\r\n    a\r\n   \r\n      b\r\n    EOT\r\n", "a\r\n   \r\n  b\r\n"),
    ])
  func flushHeredocWithCRLF(_ test: (source: String, want: String)) {
    let (value, diagnostics) = evaluate(test.source, nil).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value == .string(test.want))
  }

  @Test func noFunctionsAndEmptyFunctionsDiffer() {
    #expect(details("f()", nil) == ["Functions may not be called here."])
    #expect(details("f()", HCLEvaluationContext()) == ["Functions may not be called here."])
    #expect(
      details("f()", HCLEvaluationContext(functions: [:])) == ["There is no function named \"f\"."])
  }

  @Test func unknownFunctionDiagnostics() throws {
    let context = HCLEvaluationContext(functions: [
      "upper": CtyFunction.upper, "str::upper": CtyFunction.upper,
    ])
    #expect(
      details("uper(1)", context) == [
        "There is no function named \"uper\". Did you mean \"upper\"?"
      ])
    // Go HCL compares the short name with the full names of the namespace, so
    // it never suggests one.
    #expect(
      details("str::uper(1)", context) == [
        "There is no function named \"uper\" in namespace str::."
      ])
    #expect(
      details("str::nothing(1)", context) == [
        "There is no function named \"nothing\" in namespace str::."
      ])
    #expect(details("num::abs(1)", context) == ["There are no functions in namespace \"num::\"."])

    let diagnostic = try #require(evaluate("uper(1)", context).diagnostics.first)
    #expect(diagnostic.subject == rg(0, 1, 1, 4, 1, 5, file: "test.hcl"))
    #expect(diagnostic.context == rg(0, 1, 1, 7, 1, 8, file: "test.hcl"))
    #expect(diagnostic.expression is HCLSyntax.FunctionCallExpression)
  }

  @Test func argumentCountDiagnostics() {
    let context = HCLEvaluationContext(functions: [
      "upper": CtyFunction.upper, "min": CtyFunction.min, "format": CtyFunction.format,
    ])
    #expect(
      details("upper()", context) == [
        "Function \"upper\" expects 1 argument(s). Missing value for \"str\"."
      ])
    #expect(
      details("format()", context) == [
        "Function \"format\" expects at least 1 argument(s). Missing value for \"format\"."
      ])
    #expect(details("upper(1, 2)", context) == ["Function \"upper\" expects only 1 argument(s)."])
    #expect(evaluate("min(1, 2, 0)", context).value == .number(0))
  }

  @Test func expandedArguments() throws {
    let context = try HCLEvaluationContext(
      variables: [
        "list": .list([.number(3), .number(1)]), "set": .set([.number(2)]),
        "tuple": .tuple([.number(5), .number(4)]), "string": .string("x"),
        "nulllist": .null(.list(.number)), "nulldyn": .null(.dynamic),
        "unknownlist": .unknown(.list(.number)),
      ],
      functions: ["min": CtyFunction.min])
    #expect(evaluate("min(list...)", context).value == .number(1))
    #expect(evaluate("min(set...)", context).value == .number(2))
    #expect(evaluate("min(0, tuple...)", context).value == .number(0))
    #expect(evaluate("min(unknownlist...)", context).value == .dynamic)
    #expect(
      details("min(string...)", context) == [
        "The expanding argument (indicated by ...) must be of a tuple, list, or set type."
      ])
    #expect(
      details("min(nulllist...)", context) == [
        "The expanding argument (indicated by ...) must not be null."
      ])
    #expect(
      details("min(nulldyn...)", context) == [
        "The expanding argument (indicated by ...) must not be null."
      ])
  }

  @Test func functionCallSyntax() throws {
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array("f(\n  a,\n  b,\n)".utf8), filename: ""
    ).pair
    #expect(diagnostics.isEmpty)
    let call = try #require(expression as? HCLSyntax.FunctionCallExpression)
    #expect(call.name == "f")
    #expect(call.arguments.count == 2)
    #expect(!call.expandsLastArgument)
    #expect(call.startRange == rg(0, 1, 1, 2, 1, 3))
    #expect(call.range == rg(0, 1, 1, 14, 4, 2))

    func summaries(_ source: String) -> [String] {
      HCLSyntax.parseExpression(Array(source.utf8), filename: "").diagnostics.map(\.summary)
    }
    #expect(summaries("f(a b)") == ["Missing argument separator"])
    #expect(summaries("f(a...") == ["Missing closing parenthesis"])
    #expect(summaries("f(a..., b)") == ["Missing closing parenthesis"])
    #expect(summaries("f(a") == ["Unterminated function call"])
  }

  @Test func operatorTrees() throws {
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array("!a || b && -c * 2 >= d ? e : f".utf8), filename: ""
    ).pair
    #expect(diagnostics.isEmpty)
    let conditional = try #require(expression as? HCLSyntax.ConditionalExpression)
    let or = try #require(conditional.condition as? HCLSyntax.BinaryOperationExpression)
    #expect(or.operator == .logicalOr)
    let not = try #require(or.lhs as? HCLSyntax.UnaryOperationExpression)
    #expect(not.operator == .logicalNot)
    #expect(not.startRange == not.symbolRange)
    let and = try #require(or.rhs as? HCLSyntax.BinaryOperationExpression)
    #expect(and.operator == .logicalAnd)
    let compare = try #require(and.rhs as? HCLSyntax.BinaryOperationExpression)
    #expect(compare.operator == .greaterThanOrEqual)
    let multiply = try #require(compare.lhs as? HCLSyntax.BinaryOperationExpression)
    #expect(multiply.operator == .multiply)
    #expect(
      (multiply.lhs as? HCLSyntax.UnaryOperationExpression)?.operator == .negate)
    #expect(conditional.startRange == rg(0, 1, 1, 1, 1, 2))
    #expect(expression.variables.map(\.rootName) == ["a", "b", "c", "d", "e", "f"])

    #expect(
      HCLSyntax.parseExpression(Array("a ? b".utf8), filename: "").diagnostics.map(\.summary) == [
        "Missing false expression in conditional"
      ])
  }

  @Test func operatorDiagnostics() throws {
    #expect(
      details("-true", nil) == [
        "Unsuitable value for unary operand: number required, but have bool."
      ])
    #expect(
      details("0 / 0", nil) == [
        "Error during operation: can't divide zero by zero or infinity by infinity."
      ])
    let infinities = HCLEvaluationContext(variables: [
      "inf": .positiveInfinity, "ninf": .negativeInfinity,
    ])
    #expect(
      details("inf + ninf", infinities) == [
        "Error during operation: can't compute sum of opposing infinities."
      ])
    #expect(
      details("inf - inf", infinities) == [
        "Error during operation: can't subtract infinity from itself."
      ])
    #expect(
      details("0 * inf", infinities) == [
        "Error during operation: can't multiply zero by infinity."
      ])
    #expect(
      details("ninf / inf", infinities) == [
        "Error during operation: can't divide zero by zero or infinity by infinity."
      ])
    #expect(
      details("inf % 0", infinities) == [
        "Error during operation: can't use modulo with zero and infinity."
      ])
    #expect(
      details("1 / 0 % 2", infinities) == [
        "Error during operation: can't use modulo with an infinite dividend and a finite divisor."
      ])
    let (_, diagnostics) = evaluate("1 + x", HCLEvaluationContext(variables: ["x": .string("y")]))
      .pair
    let diagnostic = try #require(diagnostics.first)
    #expect(diagnostic.summary == "Invalid operand")
    #expect(diagnostic.detail == "Unsuitable value for right operand: a number is required.")
    #expect(diagnostic.subject == rg(4, 1, 5, 5, 1, 6, file: "test.hcl"))
    #expect(diagnostic.context == rg(0, 1, 1, 5, 1, 6, file: "test.hcl"))
    #expect(diagnostic.evaluationContext?.variables?["x"] == .string("y"))
  }

  @Test func conditionalDiagnostics() {
    let context = HCLEvaluationContext(variables: [
      "n": .null(.bool), "s": .string("x"), "o": .object(["a": .true]),
      "p": .object(["a": .number(1)]),
    ])
    #expect(
      details("n ? 1 : 2", context) == [
        "The condition value is null. Conditions must either be true or false."
      ])
    #expect(details("s ? 1 : 2", context) == ["The condition expression must be of type bool."])
    #expect(evaluate("n ? 1 : 2", context).value == .unknown(.number))
    #expect(
      details("true ? o : p", context) == [
        "The true and false result expressions must have consistent types. Type mismatch for object attribute \"a\": The 'true' value is bool, but the 'false' value is number."
      ])
    // The diagnostics of the branch that is not taken drop out.
    #expect(evaluate("true ? 1 : o.b", context).diagnostics.isEmpty)
    #expect(
      evaluate("false ? 1 : o.b", context).diagnostics.map(\.summary) == [
        "Unsupported attribute"
      ])
  }
}

@Suite struct HCLSyntaxCollectionExtraTests {
  private func parse(_ source: String) -> (any HCLSyntax.Expression, [String]) {
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "test.hcl"
    ).pair
    return (expression, diagnostics.map(\.detail))
  }

  @Test func objectKeys() {
    let context = HCLEvaluationContext(variables: [
      "n": .null(.string), "o": .emptyObject, "k": .unknown(.string), "x": .string("y"),
    ])
    // Bare names, keywords included, are strings. Parentheses make an
    // expression.
    #expect(
      evaluate("{true = 1, null = 2, x = 3, (x) = 4}", context).value
        == .object([
          "true": .number(1), "null": .number(2), "x": .number(3), "y": .number(4),
        ]))
    #expect(details("{(n) = 1}", context) == ["Can't use a null value as a key."])
    #expect(
      evaluate("{(o) = 1}", context).diagnostics.map(\.summary) == ["Incorrect key type"])
    #expect(evaluate("{(o) = 1}", context).value == .dynamic)
    #expect(evaluate("{(k) = 1}", context).value == .dynamic)
    #expect(evaluate("{(k) = 1}", context).diagnostics.isEmpty)
    #expect(
      evaluate("{x.y = 1}", context).diagnostics.map(\.summary) == ["Ambiguous attribute key"])

    let (bare, _) = parse("{x = y}")
    #expect(bare.variables.map(\.rootName) == ["y"])
    let (parenthesized, _) = parse("{(x) = y}")
    #expect(parenthesized.variables.map(\.rootName) == ["x", "y"])
  }

  @Test func forExpressionDiagnostics() throws {
    let context = try HCLEvaluationContext(variables: [
      "o": .object(["a": .number(1), "b": .number(1)]), "l": .list([.number(1)]),
      "n": .null(.bool), "s": .emptyObject,
    ])
    #expect(
      details("{for k, v in o: v => k}", context) == [
        "Two different items produced the key \"1\" in this 'for' expression. If duplicates are expected, use the ellipsis (...) after the value expression to enable grouping by key."
      ])
    #expect(
      evaluate("{for k, v in o: v => k...}", context).value
        == .object(["1": .tuple([.string("a"), .string("b")])]))
    #expect(
      details("[for x in 1: x]", context) == [
        "A value of type number cannot be used as the collection in a 'for' expression."
      ])
    #expect(
      evaluate("[for x in l: x if n]", context).diagnostics.map(\.summary) == [
        "Condition is null"
      ])
    #expect(
      evaluate("[for x in l: x if s]", context).diagnostics.map(\.summary) == [
        "Invalid 'for' condition"
      ])
    #expect(
      evaluate("{for x in l: null => x}", context).diagnostics.map(\.detail) == [
        "Key expression in 'for' expression must not produce a null value."
      ])

    #expect(
      parse("[for k, v in l: k => v]").1 == ["Key expression is not valid when building a tuple."])
    #expect(
      parse("[for v in l: v...]").1 == [
        "Grouping ellipsis (...) cannot be used when building a tuple."
      ])
    #expect(parse("{for v in l: v}").1 == ["Key expression is required when building an object."])
    #expect(parse("[for 1 in l: v]").1 == ["For expression requires variable name after 'for'."])
    #expect(
      parse("[for v l: v]").1 == [
        "For expression requires the 'in' keyword after its name declarations."
      ])
  }

  @Test func forExpressionVariables() {
    let (expression, _) = parse("[for k, v in m: [k, v, w] if k != z]")
    #expect(expression.variables.map(\.rootName) == ["m", "w", "z"])
    let (nested, _) = parse("[for x in a: [for y in x: [x, y, b]]]")
    #expect(nested.variables.map(\.rootName) == ["a", "b"])
  }

  @Test func splatSyntax() throws {
    let (expression, diagnostics) = parse("a[*].b")
    #expect(diagnostics.isEmpty)
    let splat = try #require(expression as? HCLSyntax.SplatExpression)
    let each = try #require(splat.each as? HCLSyntax.RelativeTraversalExpression)
    // The item in each is the item of the splat.
    #expect(each.source === splat.item)
    #expect(splat.startRange == splat.markerRange)
    #expect(expression.variables.map(\.rootName) == ["a"])
    // On its own, the item has no value.
    #expect(splat.item.evaluate().value == .dynamic)
    #expect(splat.item.evaluate(in: HCLEvaluationContext()).value == .dynamic)

    // The same tree in different contexts.
    let first = try HCLEvaluationContext(variables: ["a": .list([.object(["b": .number(1)])])])
    let second = HCLEvaluationContext(variables: ["a": .tuple([.object(["b": .true])])])
    #expect(try expression.evaluate(in: first).value == .list([.number(1)]))
    #expect(expression.evaluate(in: second).value == .tuple([.true]))

    #expect(
      parse("a.*.0.1").1 == [
        "When using the legacy index syntax, chaining two indexes together is not permitted. Use the proper index syntax with a full splat expression [*] instead, like [0][1]."
      ])
    #expect(
      parse("a.*.*").1 == [
        "A splat expression (*) cannot be used inside another attribute-only splat expression."
      ])
    #expect(parse("a[*").1.first?.hasPrefix("The star for a full splat operator") == true)
  }

  @Test func indexExpressions() throws {
    let (expression, diagnostics) = parse("l[i]")
    #expect(diagnostics.isEmpty)
    let index = try #require(expression as? HCLSyntax.IndexExpression)
    #expect(index.startRange == index.openRange)
    #expect(index.bracketRange == rg(1, 1, 2, 4, 1, 5, file: "test.hcl"))
    let context = try HCLEvaluationContext(variables: ["l": .list([.true]), "i": .number(1)])
    let (value, valueDiagnostics) = expression.evaluate(in: context).pair
    #expect(value == .dynamic)
    #expect(valueDiagnostics.map(\.summary) == ["Invalid index"])
    #expect(valueDiagnostics.first?.expression as? HCLSyntax.IndexExpression === index)
    #expect(valueDiagnostics.first?.evaluationContext?.variables?["i"] == .number(1))
  }

  /// A diagnostic does not show a key or a variable whose value is marked,
  /// or came from a marked collection.
  @Test(arguments: [
    "{for x in elements: x => 1}",
    "{for x in whole: x => 1}",
    "{for i, x in {a = secret, b = \"s3cret\"}: x => 1}",
    "{for x in whole: \"k\" => x.missing}",
    "[for x in [whole]: {for y in x: y => 1}]",
    "[for x in whole: {for y in [x, x]: y => 1}]",
    "[for x in whole: {for y in [1, 2]: x => y}]",
  ])
  func forExpressionHidesMarkedValues(source: String) {
    let plain = CtyValue.string("s3cret")
    let secret = plain.marked("sensitive")
    let context = HCLEvaluationContext(variables: [
      "secret": secret, "elements": .tuple([secret, secret]),
      "whole": CtyValue.tuple([plain, plain]).marked("sensitive"),
    ])
    let diagnostics = evaluate(source, context).diagnostics
    #expect(diagnostics.hasErrors)
    let text = HCLDiagnosticTextWriter(files: [:]).text(for: diagnostics)
    #expect(!text.contains("s3cret"), "\(text)")
  }

  /// A variable of an inner scope that hides one with the same name is shown.
  @Test func forExpressionShowsOtherValues() {
    let context = HCLEvaluationContext(variables: [
      "whole": CtyValue.tuple([.string("s3cret")]).marked("sensitive")
    ])
    let diagnostics = evaluate("[for x in whole: [for x in [\"open\"]: x.missing]]", context)
      .diagnostics
    let text = HCLDiagnosticTextWriter(files: [:]).text(for: diagnostics)
    #expect(diagnostics.hasErrors && !text.contains("s3cret"), "\(text)")
  }
}
