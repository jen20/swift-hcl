import Cty
import HCL
import Testing

private func unknownString(prefix: String? = nil) -> CtyValue {
  CtyValue.unknown(.string).refined {
    $0.excludeNull()
    if let prefix { $0.requirePrefix(exactly: prefix) }
  }
}

private let templateCases: [ParseAndValueCase] = try! [
  ParseAndValueCase("1", "1", nil, .string("1"), 0),
  ParseAndValueCase("(1)", "(1)", nil, .string("(1)"), 0),
  ParseAndValueCase("true", "true", nil, .string("true"), 0),
  ParseAndValueCase("_hello_world_", "\nhello world\n", nil, .string("\nhello world\n"), 0),
  ParseAndValueCase(
    "hello_${\"world\"}", "hello ${\"world\"}", nil, .string("hello world"), 0),
  // Backslash escapes are not supported in bare templates.
  ParseAndValueCase("hello\\nworld", #"hello\nworld"#, nil, .string(#"hello\nworld"#), 0),
  ParseAndValueCase("hello_${12.5}", "hello ${12.5}", nil, .string("hello 12.5"), 0),
  ParseAndValueCase(
    "silly_${\"${\"nesting\"}\"}", #"silly ${"${"nesting"}"}"#, nil, .string("silly nesting"), 0),
  ParseAndValueCase(
    "silly_${\"${true}\"}", #"silly ${"${true}"}"#, nil, .string("silly true"), 0),
  ParseAndValueCase(
    "hello_$${escaped}", "hello $${escaped}", nil, .string("hello ${escaped}"), 0),
  ParseAndValueCase(
    "hello_$$nonescape", "hello $$nonescape", nil, .string("hello $$nonescape"), 0),
  ParseAndValueCase("hello_%${\"world\"}", #"hello %${"world"}"#, nil, .string("hello %world"), 0),
  // Any single expression is unwrapped without a conversion to a string.
  ParseAndValueCase("${true}", "${true}", nil, .true, 0),
  ParseAndValueCase("trim_${~_\"trim\"}", #"trim ${~ "trim"}"#, nil, .string("trimtrim"), 0),
  ParseAndValueCase("${\"trim\"_~}_trim", #"${"trim" ~} trim"#, nil, .string("trimtrim"), 0),
  ParseAndValueCase(
    "trim_${~\"trim\"~}_trim", "trim\n${~\"trim\"~}\ntrim", nil, .string("trimtrimtrim"), 0),
  // Trimming the spaces cannot reduce the template to a single expression.
  ParseAndValueCase("_${~_true_~}_", " ${~ true ~} ", nil, .string("true"), 0),
  // Trimming cannot reach into a neighboring interpolation.
  ParseAndValueCase(
    "${\"hello_\"}${~\"trim\"~}${\"_hello\"}", #"${"hello "}${~"trim"~}${" hello"}"#, nil,
    .string("hello trim hello"), 0),
  // Trimming does nothing if the neighbors are not literal strings.
  ParseAndValueCase(
    "${true}${~\"trim\"~}${true}", #"${true}${~"trim"~}${true}"#, nil, .string("truetrimtrue"), 0),
  ParseAndValueCase(
    "%{_if_true_~}_hello_%{~_endif_}", "%{ if true ~} hello %{~ endif }", nil, .string("hello"), 0),
  ParseAndValueCase(
    "%{_if_false_~}_hello_%{~_endif}", "%{ if false ~} hello %{~ endif}", nil, .string(""), 0),
  ParseAndValueCase(
    "%{_if_true_~}_hello_%{~_else_~}_goodbye_%{~_endif_}",
    "%{ if true ~} hello %{~ else ~} goodbye %{~ endif }", nil, .string("hello"), 0),
  ParseAndValueCase(
    "%{_if_false_~}_hello_%{~_else_~}_goodbye_%{~_endif_}",
    "%{ if false ~} hello %{~ else ~} goodbye %{~ endif }", nil, .string("goodbye"), 0),
  ParseAndValueCase(
    "%{_if_true_~}_%{~_if_false_~}_hello_%{~_else_~}_goodbye_%{~_endif_~}_%{~_endif_}",
    "%{ if true ~} %{~ if false ~} hello %{~ else ~} goodbye %{~ endif ~} %{~ endif }", nil,
    .string("goodbye"), 0),
  ParseAndValueCase(
    "%{_if_false_~}_%{~_if_false_~}_hello_%{~_else_~}_goodbye_%{~_endif_~}_%{~_endif_}",
    "%{ if false ~} %{~ if false ~} hello %{~ else ~} goodbye %{~ endif ~} %{~ endif }", nil,
    .string(""), 0),
  // "of" is not a valid control keyword, so "endif" is also unexpected.
  ParseAndValueCase(
    "%{_of_true_~}_hello_%{~_endif}", "%{ of true ~} hello %{~ endif}", nil, unknownString(), 2),
  ParseAndValueCase(
    "%{_for_v_in_[\"a\",_\"b\",_\"c\"]_}${v}%{_endfor_}",
    #"%{ for v in ["a", "b", "c"] }${v}%{ endfor }"#, nil, .string("abc"), 0),
  ParseAndValueCase(
    "%{_for_v_in_[\"a\",_\"b\",_\"c\"]_}_${v}_%{_endfor_}",
    #"%{ for v in ["a", "b", "c"] } ${v} %{ endfor }"#, nil, .string(" a  b  c "), 0),
  ParseAndValueCase(
    "%{_for_v_in_[\"a\",_\"b\",_\"c\"]_~}_${v}_%{~_endfor_}",
    #"%{ for v in ["a", "b", "c"] ~} ${v} %{~ endfor }"#, nil, .string("abc"), 0),
  ParseAndValueCase(
    "%{_for_v_in_[]_}${v}%{_endfor_}", "%{ for v in [] }${v}%{ endfor }", nil, .string(""), 0),
  ParseAndValueCase(
    "%{_for_i,_v_in_[\"a\",_\"b\",_\"c\"]_}${i}${v}%{_endfor_}",
    #"%{ for i, v in ["a", "b", "c"] }${i}${v}%{ endfor }"#, nil, .string("0a1b2c"), 0),
  ParseAndValueCase(
    "%{_for_k,_v_in_{\"A\"_=_\"a\",_\"B\"_=_\"b\",_\"C\"_=_\"c\"}_}${k}${v}%{_endfor_}",
    #"%{ for k, v in {"A" = "a", "B" = "b", "C" = "c"} }${k}${v}%{ endfor }"#, nil,
    .string("AaBbCc"), 0),
  ParseAndValueCase(
    "%{_for_v_in_[\"a\",_\"b\",_\"c\"]_}${v}${nl}%{_endfor_}",
    #"%{ for v in ["a", "b", "c"] }${v}${nl}%{ endfor }"#,
    HCLEvaluationContext(variables: ["nl": .string("\n")]), .string("a\nb\nc\n"), 0),
  // Backslash escapes are not interpreted in template literals.
  ParseAndValueCase("\\n", #"\n"#, nil, .string(#"\n"#), 0),
  // An invalid escape, which must give no error.
  ParseAndValueCase("\\uu1234", #"\uu1234"#, nil, .string(#"\uu1234"#), 0),
  ParseAndValueCase("$", "$", nil, .string("$"), 0),
  ParseAndValueCase("$$", "$$", nil, .string("$$"), 0),
  ParseAndValueCase("%", "%", nil, .string("%"), 0),
  ParseAndValueCase("%%", "%%", nil, .string("%%"), 0),
  ParseAndValueCase(
    "hello_%%{_if_true_}world%%{_endif_}", "hello %%{ if true }world%%{ endif }", nil,
    .string("hello %{ if true }world%{ endif }"), 0),
  ParseAndValueCase(
    "hello_$%{_if_true_}world%{_endif_}", "hello $%{ if true }world%{ endif }", nil,
    .string("hello $world"), 0),
  // Unexpected endif directive.
  ParseAndValueCase("%{_endif_}", "%{ endif }", nil, unknownString(), 1),
  // Unexpected endfor directive.
  ParseAndValueCase("%{_endfor_}", "%{ endfor }", nil, unknownString(), 1),
  // A static prefix is kept as a refinement of an unknown result.
  ParseAndValueCase(
    "test_${unknown}", "test_${unknown}",
    HCLEvaluationContext(variables: ["unknown": .unknown(.string)]), unknownString(prefix: "test_"),
    0),
  // A dynamic known prefix is kept as a refinement of an unknown result.
  ParseAndValueCase(
    "test_${known}_${unknown}", "test_${known}_${unknown}",
    HCLEvaluationContext(variables: ["known": .string("known"), "unknown": .unknown(.string)]),
    unknownString(prefix: "test_known_"), 0),
  // The prefix refinement is at most 128 bytes long.
  ParseAndValueCase(
    String(repeating: "_", count: 130) + "${unknown}",
    String(repeating: "_", count: 130) + "${unknown}",
    HCLEvaluationContext(variables: ["unknown": .unknown(.string)]),
    unknownString(prefix: String(repeating: "_", count: 128)), 0),
  // All marks pass through, so that the result is always consistent.
  ParseAndValueCase(
    "hello%{_if_false_}_${target}%{_endif_}", "hello%{ if false } ${target}%{ endif }",
    HCLEvaluationContext(variables: ["target": CtyValue.string("world").marked("sensitive")]),
    CtyValue.string("hello").marked("sensitive"), 0),
  // The marks of interpolated values pass through.
  ParseAndValueCase(
    "${greeting}_${target}", "${greeting} ${target}",
    HCLEvaluationContext(variables: [
      "greeting": CtyValue.string("hello").marked("english"),
      "target": CtyValue.string("world").marked("sensitive"),
    ]),
    CtyValue.string("hello world").withMarks(CtyValueMarks("english", "sensitive")), 0),
  // Marks pass through traversals of complex values.
  ParseAndValueCase(
    "Authenticate_with_\"${secrets.passphrase}\"", #"Authenticate with "${secrets.passphrase}""#,
    HCLEvaluationContext(variables: [
      "secrets": CtyValue.map([
        "passphrase": CtyValue.string("my voice is my passport").marked("sensitive")
      ]).marked("sensitive")
    ]),
    CtyValue.string(#"Authenticate with "my voice is my passport""#)
      .withMarks(CtyValueMarks("sensitive")), 0),
  // A loop over a marked collection.
  ParseAndValueCase(
    "%{_for_s_in_secrets_}${s}%{_endfor_}", "%{ for s in secrets }${s}%{ endfor }",
    HCLEvaluationContext(variables: [
      "secrets": CtyValue.list([.string("foo"), .string("bar"), .string("baz")]).marked(
        "sensitive")
    ]),
    CtyValue.string("foobarbaz").marked("sensitive"), 0),
  // The marks of the elements pass through to the result.
  ParseAndValueCase(
    "%{_for_s_in_secrets_}${s}%{_endfor_}#01", "%{ for s in secrets }${s}%{ endfor }",
    HCLEvaluationContext(variables: [
      "secrets": .list([.string("foo"), CtyValue.string("bar").marked("sensitive"), .string("baz")])
    ]),
    CtyValue.string("foobarbaz").marked("sensitive"), 0),
  // Lots of marks.
  ParseAndValueCase(
    "%{_for_s_in_secrets_}${s}%{_endfor_}#02", "%{ for s in secrets }${s}%{ endfor }",
    HCLEvaluationContext(variables: [
      "secrets": CtyValue.list([
        CtyValue.string("foo").marked("x"), CtyValue.string("bar").marked("y"),
        CtyValue.string("baz").marked("z"),
      ]).marked("x")  // a second x
    ]),
    CtyValue.string("foobarbaz").withMarks(CtyValueMarks("x", "y", "z")), 0),
  // The marks of unknown values pass through.
  ParseAndValueCase(
    "test_${target}", "test_${target}",
    HCLEvaluationContext(variables: ["target": CtyValue.unknown(.string).marked("sensitive")]),
    CtyValue.unknown(.string).marked("sensitive").refined {
      $0.excludeNull()
      $0.requirePrefix(exactly: "test_")
    }, 0),
]

@Suite struct HCLSyntaxExpressionTemplateTests {
  @Test("TestTemplateExprParseAndValue", arguments: templateCases)
  func parseAndValue(_ test: ParseAndValueCase) {
    let (expression, parseDiagnostics) = HCLSyntax.parseTemplate(
      Array(test.input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair

    // A template with parse errors is not evaluated: its value would
    // mean nothing.
    var got = test.want
    var valueDiagnostics = HCLDiagnostics()
    if !parseDiagnostics.hasErrors {
      (got, valueDiagnostics) = expression.evaluate(in: test.context).pair
    }

    #expect(
      parseDiagnostics.count + valueDiagnostics.count == test.diagnosticCount,
      "\(parseDiagnostics) \(valueDiagnostics)")
    #expect(got == test.want, "wrong result \(got.debugDescription)")
  }

  @Test("TestTemplateExprGracefulValue")
  func gracefulValue() {
    // The template is invalid, so the diagnostics do not matter.
    let (expression, _) = HCLSyntax.parseTemplate(
      Array("prefix${provider::}".utf8), filename: "",
      start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    let (got, _) = expression.evaluate().pair  // must not crash
    #expect(got == CtyValue.unknown(.string).refinedAsNotNull(), "\(got.debugDescription)")
  }

  @Test("TestTemplateExprWrappedGracefulValue")
  func wrappedGracefulValue() {
    // The template is invalid, so the diagnostics do not matter.
    let (expression, _) = HCLSyntax.parseTemplate(
      Array("${provider::}".utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    let (got, _) = expression.evaluate().pair  // must not crash
    #expect(got == .dynamic, "\(got.debugDescription)")
  }

  @Test(
    "TestTemplateExprIsStringLiteral",
    arguments: [
      // A simple string is a string literal.
      ("a", true),
      // Escapes tokenize into more than one literal, which the parser
      // joins.
      ("a$b", true),
      ("a%%b", true),
      ("a\nb", true),
      ("a$${\"b\"}", true),
      // Wrapped values (as in HIL) are not string literals, for legacy
      // reasons.
      ("${1}", false),
      ("${\"b\"}", false),
      // Nor are templates of only literal values.
      ("a${1}", false),
      ("a${\"b\"}", false),
    ])
  func isStringLiteral(_ input: String, _ want: Bool) throws {
    let (expression, diagnostics) = HCLSyntax.parseTemplate(Array(input.utf8), filename: "").pair
    try #require(diagnostics.isEmpty, "\(diagnostics)")
    if let template = expression as? HCLSyntax.TemplateExpression {
      #expect(template.isStringLiteral == want)
    }
  }
}
