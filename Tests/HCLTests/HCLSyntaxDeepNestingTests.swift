// Input nested deeper than a recursive parser, evaluator, walk
// or release can handle.

import Cty
import CtyStdlib
import HCL
import TestSupport
import Testing

private let depth = 100_000

private func repeated(_ text: String, _ count: Int = depth) -> String {
  String(repeating: text, count: count)
}

@Suite struct HCLSyntaxDeepNestingTests {
  @Test func deeplyNestedBlocks() throws {
    let source = repeated("a {\n") + "x = 1\n" + repeated("}\n")
    let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "deep.hcl")
      .pair
    #expect(diagnostics.isEmpty)

    let schema = HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "a")])
    var body = file.body
    for _ in 0..<depth {
      let (content, contentDiagnostics) = body.content(matching: schema).pair
      try #require(contentDiagnostics.isEmpty && content.blocks.count == 1)
      body = content.blocks[0].body
    }
    let (attributes, attributeDiagnostics) = body.attributesOnly().pair
    #expect(attributeDiagnostics.isEmpty)
    #expect(attributes["x"]?.expression.evaluate().value == .number(1))
    #expect(attributes["x"]?.range.start.line == depth + 1)
  }

  @Test func deeplyNestedUnclosedBlocks() {
    let source = repeated("a {\n") + repeated("}\n", depth - 1)
    let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "deep.hcl")
      .pair
    #expect(diagnostics.map(\.summary) == ["Unclosed configuration block"])
    #expect(diagnostics.first?.subject?.start.line == 1)
    #expect((file.body as? HCLSyntax.Body)?.blocks.count == 1)
  }

  @Test func deeplyNestedSingleLineBlocks() {
    // Each block but the innermost has a block on its own line inside it.
    let source = repeated("a {\n") + "b { x = 1 }\n" + repeated("}\n")
    let (_, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "deep.hcl")
      .pair
    #expect(diagnostics.isEmpty)
  }

  @Test func deeplyNestedParentheses() {
    let source = repeated("(") + "x.y" + repeated(")")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(expression.range.end.byte == 2 * depth + 3)
    #expect(expression.startRange.start.byte == depth)

    let context = HCLEvaluationContext(variables: ["x": .object(["y": .string("deep")])])
    #expect(expression.evaluate(in: context).value == .string("deep"))
    #expect(expression.variables.map(\.rootName) == ["x"])
  }

  @Test func deeplyNestedParenthesesWithTraversals() {
    // Each level is the source of a relative traversal.
    let source = repeated("(") + "x" + repeated(").y")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    var value = CtyValue.string("deep")
    for _ in 0..<depth {
      value = .object(["y": value])
    }
    #expect(
      expression.evaluate(in: HCLEvaluationContext(variables: ["x": value])).value
        == .string("deep"))

    // An error deep inside gives its diagnostic once.
    let (_, valueDiagnostics) = expression.evaluate(
      in: HCLEvaluationContext(variables: ["x": .object(["z": .true])])
    ).pair
    #expect(valueDiagnostics.map(\.summary) == ["Unsupported attribute"])
  }

  @Test func deeplyNestedUnclosedParentheses() {
    let source = "a = " + repeated("(") + "1"
    let (_, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "deep.hcl")
      .pair
    #expect(diagnostics.map(\.summary) == ["Unbalanced parentheses"])
  }

  @Test func longChainsOfBinaryOperators() {
    // Each operator takes the operation before it as its left operand.
    let source = "x" + repeated(" + 1")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(expression is HCLSyntax.BinaryOperationExpression)
    #expect(expression.startRange == rg(0, 1, 1, 1, 1, 2, file: "deep.hcl"))
    #expect(expression.variables.map(\.rootName) == ["x"])
    let (value, valueDiagnostics) = expression.evaluate(
      in: HCLEvaluationContext(variables: ["x": .number(1)])
    ).pair
    #expect(valueDiagnostics.isEmpty)
    #expect(value == .number(depth + 1))

    // An error deep inside gives its diagnostic once.
    let (_, errorDiagnostics) = expression.evaluate(
      in: HCLEvaluationContext(variables: ["x": .true])
    ).pair
    #expect(errorDiagnostics.map(\.summary) == ["Invalid operand"])
  }

  @Test func deeplyNestedUnaryOperators() {
    let (negated, negatedDiagnostics) = HCLSyntax.parseExpression(
      Array((repeated("-") + "2").utf8), filename: "deep.hcl"
    ).pair
    #expect(negatedDiagnostics.isEmpty)
    #expect(negated.evaluate().value == .number(2))

    let (notted, nottedDiagnostics) = HCLSyntax.parseExpression(
      Array((repeated("!") + "x").utf8), filename: "deep.hcl"
    ).pair
    #expect(nottedDiagnostics.isEmpty)
    #expect(notted.variables.map(\.rootName) == ["x"])
    #expect(notted.evaluate(in: HCLEvaluationContext(variables: ["x": .false])).value == .false)
  }

  @Test func deeplyNestedConditionals() {
    // Each conditional is the true result of the one before it.
    let source = repeated("x ? ") + "1" + repeated(" : 0")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(
      expression.evaluate(in: HCLEvaluationContext(variables: ["x": .true])).value == .number(1))
    #expect(
      expression.evaluate(in: HCLEvaluationContext(variables: ["x": .false])).value == .number(0))

    // Each one is the false result of the one before it.
    let (chain, chainDiagnostics) = HCLSyntax.parseExpression(
      Array((repeated("x ? 0 : ") + "1").utf8), filename: "deep.hcl"
    ).pair
    #expect(chainDiagnostics.isEmpty)
    #expect(chain.evaluate(in: HCLEvaluationContext(variables: ["x": .false])).value == .number(1))
  }

  @Test func deeplyNestedFunctionCalls() {
    let source = repeated("f(") + "x" + repeated(")")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(expression.variables.map(\.rootName) == ["x"])
    let context = HCLEvaluationContext(
      variables: ["x": .number(-3)], functions: ["f": CtyFunction.absolute])
    #expect(expression.evaluate(in: context).value == .number(3))

    // An error deep inside gives its diagnostic once.
    let (_, errorDiagnostics) = expression.evaluate(
      in: HCLEvaluationContext(variables: ["x": .true])
    ).pair
    #expect(errorDiagnostics.map(\.summary) == ["Function calls not allowed"])
  }

  @Test func deeplyNestedUnclosedExpressions() {
    let calls = "a = " + repeated("f(") + "1"
    let (_, callDiagnostics) = HCLSyntax.parseConfiguration(Array(calls.utf8), filename: "deep.hcl")
      .pair
    #expect(callDiagnostics.map(\.summary) == ["Unterminated function call"])

    let mixed = "a = " + repeated("-(x ? f(", depth / 3)
    let (_, mixedDiagnostics) = HCLSyntax.parseConfiguration(
      Array(mixed.utf8), filename: "deep.hcl"
    ).pair
    #expect(mixedDiagnostics.map(\.summary) == ["Missing expression"])
  }

  @Test func deeplyNestedCollections() {
    var want = CtyValue.number(1)
    for _ in 0..<depth {
      want = .tuple([want])
    }

    let (tuple, tupleDiagnostics) = HCLSyntax.parseExpression(
      Array((repeated("[") + "x" + repeated("]")).utf8), filename: "deep.hcl"
    ).pair
    #expect(tupleDiagnostics.isEmpty)
    #expect(tuple.variables.map(\.rootName) == ["x"])
    #expect(tuple.evaluate(in: HCLEvaluationContext(variables: ["x": .number(1)])).value == want)

    let (object, objectDiagnostics) = HCLSyntax.parseExpression(
      Array((repeated("{a = ") + "x" + repeated("}")).utf8), filename: "deep.hcl"
    ).pair
    #expect(objectDiagnostics.isEmpty)
    #expect(object.variables.map(\.rootName) == ["x"])
    #expect(
      object.evaluate(in: HCLEvaluationContext(variables: ["x": .number(1)])).diagnostics.isEmpty)

    let (_, unclosedDiagnostics) = HCLSyntax.parseExpression(
      Array(repeated("[{a = ", depth / 2).utf8), filename: "deep.hcl"
    ).pair
    #expect(unclosedDiagnostics.map(\.summary) == ["Missing expression"])
  }

  @Test func deeplyNestedForExpressions() throws {
    let source = repeated("[for v in ") + "x" + repeated(": v]")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    // Each v is local to its own for expression.
    #expect(expression.variables.map(\.rootName) == ["x"])
    let context = try HCLEvaluationContext(variables: ["x": .list([.number(1)])])
    #expect(expression.evaluate(in: context).value == .tuple([.number(1)]))
  }

  @Test func deeplyNestedSplatsAndIndexes() {
    let (splat, splatDiagnostics) = HCLSyntax.parseExpression(
      Array(("x" + repeated("[*]")).utf8), filename: "deep.hcl"
    ).pair
    #expect(splatDiagnostics.isEmpty)
    var want = CtyValue.number(1)
    for _ in 0..<depth {
      want = .tuple([want])
    }
    #expect(splat.evaluate(in: HCLEvaluationContext(variables: ["x": .number(1)])).value == want)

    let (chain, chainDiagnostics) = HCLSyntax.parseExpression(
      Array(("x" + repeated("[i]")).utf8), filename: "deep.hcl"
    ).pair
    #expect(chainDiagnostics.isEmpty)
    #expect(chain.variables.count == depth + 1)
    let context = HCLEvaluationContext(variables: ["x": .dynamic, "i": .number(0)])
    #expect(chain.evaluate(in: context).value == .dynamic)

    let (keys, keyDiagnostics) = HCLSyntax.parseExpression(
      Array((repeated("x[") + "i" + repeated("]")).utf8), filename: "deep.hcl"
    ).pair
    #expect(keyDiagnostics.isEmpty)
    #expect(keys.evaluate(in: context).value == .dynamic)
  }

  @Test func deeplyNestedTemplates() {
    // Each template is an interpolation and an empty template, so the
    // start range of each is that of the template inside it, and the
    // result does not grow with the depth.
    let source = repeated("\"${") + "x" + repeated("}${\"\"}\"")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(expression.startRange.start.byte == 3 * depth)
    #expect(expression.variables.map(\.rootName) == ["x"])
    let context = HCLEvaluationContext(variables: ["x": .string("b")])
    #expect(expression.evaluate(in: context).value == .string("b"))
  }

  @Test func deeplyNestedUnclosedTemplates() {
    let source = "a = " + repeated("\"${")
    let (_, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "deep.hcl")
      .pair
    #expect(diagnostics.hasErrors)
  }

  @Test func deeplyNestedHeredocs() {
    let source = repeated("<<EOT\n${") + "x" + repeated("}\nEOT\n")
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array(source.utf8), filename: "deep.hcl"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(expression.variables.map(\.rootName) == ["x"])
  }

  @Test func deeplyNestedTemplateDirectives() {
    let ifs = repeated("%{if true}") + "x" + repeated("%{endif}")
    let (ifTemplate, ifDiagnostics) = HCLSyntax.parseTemplate(Array(ifs.utf8), filename: "deep")
      .pair
    #expect(ifDiagnostics.isEmpty)
    #expect(ifTemplate.evaluate().value == .string("x"))

    let fors = repeated("%{for v in [1]}") + "${v}" + repeated("%{endfor}")
    let (forTemplate, forDiagnostics) = HCLSyntax.parseTemplate(Array(fors.utf8), filename: "deep")
      .pair
    #expect(forDiagnostics.isEmpty)
    #expect(forTemplate.variables.isEmpty)
    #expect(forTemplate.evaluate().value == .string("1"))
  }

  @Test func deeplyNestedUnclosedTemplateDirectives() {
    let source = repeated("%{if true}") + "x"
    let (_, diagnostics) = HCLSyntax.parseTemplate(Array(source.utf8), filename: "deep").pair
    // Each if directive is missing its endif.
    #expect(diagnostics.count == depth)
    #expect(diagnostics.allSatisfy { $0.summary == "Unexpected end of template" })
  }

  @Test func deeplyNestedStaticAnalysis() throws {
    let source = repeated("a {\n") + "x = y" + repeated("[*].z") + "\n" + repeated("}\n")
    let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "deep.hcl")
      .pair
    #expect(diagnostics.isEmpty)
    let body = try #require(file.body as? HCLSyntax.Body)

    // Body, attribute and expression nodes, and a block per level.
    #expect(body.descendants.reduce(0) { count, _ in count + 1 } >= 3 * depth)

    let position = HCLPosition(line: depth + 1, column: 3, byte: 4 * depth + 2)
    #expect(file.blocks(at: position).count == depth)
    #expect(file.innermostBlock(at: position)?.type == "a")
    let attribute = try #require(file.attribute(at: position))
    #expect(attribute.name == "x")

    let (pattern, patternDiagnostics) = result(
      try attribute.expression.requireStaticTraversalPattern())
    #expect(patternDiagnostics.isEmpty)
    #expect(pattern?.path.count == 2 * depth)
    #expect(attribute.expression.variables.map(\.rootName) == ["y"])
  }
}
