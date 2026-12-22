import Cty
import HCL
import Testing

// Internal declarations used: HCLWrite.format(_: TokenSequence), through
// formattedTokens, because the tests format the tokens of the file in
// place before they compare them. TestObjectConsExprValueFor and
// TestInTreeAssertUnattached_afterAppend build and check the tree with the
// internal node types, the node fields and Node.parent.
@testable import HCLWrite

struct EscapedKeyCase: Sendable, CustomTestStringConvertible {
  var id: String
  var key: String
  var wantKey: String
  var testDescription: String { id }
}

struct SetItemRawCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var attrName: String
  var key: String
  var tokens: [TokenFixture]
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct SetItemValueCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var attrName: String
  var key: String
  var ctyValue: CtyValue
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct SetItemTraversalCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var attrName: String
  var key: String
  var traversal: HCLTraversal
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct SourceCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var want: String
  var testDescription: String { id }
}

struct LayoutCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var set: [String]
  var want: String
  var testDescription: String { id }
}

private let nonIdentifierKeyCases: [(name: String, key: String)] = [
  ("space", "a hat"),
  ("dot", "hat.band"),
  ("leading num", "1hat"),
]

/// Parses the source, and gives the file and the object constructor of
/// attribute `a`.
private func parseTestObjectA(
  _ source: String, sourceLocation: SourceLocation = #_sourceLocation
) throws -> (file: HCLWrite.File, object: HCLWrite.ObjectConstructorExpression) {
  let (file, diagnostics) = HCLWrite.parseConfiguration(Array(source.utf8), filename: "").pair
  try #require(!diagnostics.hasErrors, "\(diagnostics)", sourceLocation: sourceLocation)
  let parsed = try #require(file, sourceLocation: sourceLocation)
  let object = try #require(
    parsed.body.attribute(named: "a")?.expression.objectConstructor,
    "attribute a is not an object constructor expression", sourceLocation: sourceLocation)
  return (parsed, object)
}

/// Parses the source, changes the object constructor of attribute `a` with
/// `change`, and gives the source of the result. The result must be valid
/// HCL.
private func setObjectItem(
  _ source: String, sourceLocation: SourceLocation = #_sourceLocation,
  _ change: (HCLWrite.ObjectConstructorExpression) throws -> Void
) throws -> String {
  let (file, object) = try parseTestObjectA(source, sourceLocation: sourceLocation)
  try change(object)
  let result = file.bytes
  let (_, diagnostics) = HCLSyntax.parseConfiguration(result, filename: "").pair
  try #require(
    !diagnostics.hasErrors,
    "result is not valid HCL: \(diagnostics)\n\(String(decoding: result, as: UTF8.self))",
    sourceLocation: sourceLocation)
  return String(decoding: result, as: UTF8.self)
}

/// The string without the prefix, if it has it.
private func trimPrefix(_ string: String, _ prefix: String) -> String {
  string.hasPrefix(prefix) ? String(string.dropFirst(prefix.count)) : string
}

@Suite struct HCLWriteASTObjectConsExprEditTests {
  @Test("TestObjectConsExprSetItem_escapedKey", arguments: setItemEscapedKeyCases)
  func setItemEscapedKey(_ test: EscapedKeyCase) throws {
    let (file, object) = try parseTestObjectA("a = {}\n")
    try object.setItem(test.key, value: .string("bowler"))
    #expect(object.item(for: test.key) != nil, "item(for:) did not find the item just set")

    let result = file.bytes
    let source = String(decoding: result, as: UTF8.self)
    #expect(source.contains(test.wantKey + " = "), "key not written as \(test.wantKey)")

    let (native, diagnostics) = HCLSyntax.parseConfiguration(result, filename: "").pair
    try #require(!diagnostics.hasErrors, "result is not valid HCL: \(diagnostics)")
    let (attributes, _) = native.body.attributesOnly().pair
    let expression = try #require(attributes["a"]).expression
    let (value, valueDiagnostics) = expression.evaluate().pair
    try #require(!valueDiagnostics.hasErrors, "\(valueDiagnostics)")
    #expect(value == .object([test.key: .string("bowler")]))
  }

  @Test("TestObjectConsExprSetItemRaw", arguments: setItemRawCases)
  func setItemRaw(_ test: SetItemRawCase) throws {
    let file = try mustParseConfig(test.src)
    let attribute = try #require(file.body.attribute(named: test.attrName))
    let object = try #require(attribute.expression.objectConstructor)
    object.setItem(test.key, rawTokens: tokens(test.tokens))
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestObjectConsExprSetItemValue", arguments: setItemValueCases)
  func setItemValue(_ test: SetItemValueCase) throws {
    let file = try mustParseConfig(test.src)
    let attribute = try #require(file.body.attribute(named: test.attrName))
    let object = try #require(attribute.expression.objectConstructor)
    try object.setItem(test.key, value: test.ctyValue)
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestObjectConsExprSetItemTraversal", arguments: setItemTraversalCases)
  func setItemTraversal(_ test: SetItemTraversalCase) throws {
    let file = try mustParseConfig(test.src)
    let attribute = try #require(file.body.attribute(named: test.attrName))
    let object = try #require(attribute.expression.objectConstructor)
    object.setItem(test.key, traversal: test.traversal)
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  #if !os(WASI)
    // A precondition stops the process, so each case runs in a child
    // process.
    @Test("TestObjectConsExprSetItem_attachedExprPanics/expression_attached_by_the_parser")
    func setItemAttachedByParserStops() async {
      await #expect(processExitsWith: .failure) {
        let (_, object) = try parseTestObjectA("a = { hat = \"derby\", cat = \"calico\" }\n")
        let attached = try #require(object.value(for: "hat"))
        object.setItem("cat", expression: attached)
      }
    }

    @Test(
      "TestObjectConsExprSetItem_attachedExprPanics/new_expression_attached_by_a_previous_SetItem")
    func setItemAttachedBySetItemStops() async {
      await #expect(processExitsWith: .failure) {
        let (_, object) = try parseTestObjectA("a = { hat = \"derby\", cat = \"calico\" }\n")
        let expression = try HCLWrite.Expression(literal: .string("bowler"))
        object.setItem("hat", expression: expression)
        object.setItem("cat", expression: expression)
      }
    }
  #endif

  @Test("TestObjectConsExprSetItem_quotedKey", arguments: setItemQuotedKeyCases)
  func setItemQuotedKey(_ test: SourceCase) throws {
    let got = try setObjectItem(test.src) { object in
      try object.setItem("hat", value: .string("bowler"))
    }
    #expect(got == test.want)
  }

  @Test("TestObjectConsExprSetItem_nonIdentifierKey", arguments: nonIdentifierKeyCases)
  func setItemNonIdentifierKey(_ test: (name: String, key: String)) throws {
    let got = try setObjectItem("a = {\n  cat = \"calico\"\n}\n") { object in
      try object.setItem(test.key, value: .string("bowler"))
      // A key that was just set can be found again.
      #expect(object.item(for: test.key) != nil, "item(for:) did not find the item just set")
    }
    // The formatter aligns the "=" signs, which depends on the length of
    // the key.
    let want = HCLWrite.format(
      Array("a = {\n  cat = \"calico\"\n  \"\(test.key)\" = \"bowler\"\n}\n".utf8))
    #expect(got == String(decoding: want, as: UTF8.self))
  }

  // A precondition stops the second setItem, so
  // setItemAttachedByParserStops checks the stop, and this test checks the
  // tree without the call. The precondition is the first thing that the
  // call checks, so the call changes nothing before it stops.
  @Test("TestObjectConsExprSetItem_attachedExprAliasing")
  func setItemAttachedExpressionAliasing() throws {
    let (file, object) = try parseTestObjectA("a = { hat = var.derby, cat = \"calico\" }\n")
    try #require(object.value(for: "hat")).renameVariablePrefix(
      ["var"], to: ["local"])
    #expect(
      String(decoding: file.bytes, as: UTF8.self)
        == "a = { hat = local.derby, cat = \"calico\" }\n")
  }

  @Test("TestObjectConsExprSetItem_layout", arguments: setItemLayoutCases)
  func setItemLayout(_ test: LayoutCase) throws {
    let source = trimPrefix(test.src, "\n")
    let want = trimPrefix(test.want, "\n")
    // setObjectItem checks that the result is valid HCL.
    let got = try setObjectItem(source) { object in
      for key in test.set {
        try object.setItem(key, value: .string("bowler"))
      }
    }
    // The layout is the one that a person would write...
    #expect(got == want)
    // ...and in the canonical form, so callers do not need to format it.
    #expect(String(decoding: HCLWrite.format(Array(got.utf8)), as: UTF8.self) == got)
  }

  @Test("TestObjectConsExprValueFor")
  func valueFor() throws {
    let identifier = HCLWrite.Identifier(HCLWrite.TokenSequence.identifier("hat")[0])
    let key = HCLWrite.ObjectConstructorKeyExpression(HCLWrite.NodeCell(identifier))

    let valueExpression = HCLWrite.Expression(
      rawTokens: try HCLWrite.TokenSequence(literal: .string("fez")))
    let value = HCLWrite.ObjectConstructorValue()
    value.expressionNode = value.children.append(valueExpression)

    let item = HCLWrite.ObjectConstructorItem()
    item.keyNode = item.children.append(key)
    item.valueNode = item.children.append(value)

    let object = HCLWrite.ObjectConstructorExpression()
    object.itemNodes.add(object.children.append(item))

    let found = try #require(object.value(for: "hat"))
    #expect(text(found.tokens) == "\"fez\"")
  }

  @Test(
    "A heredoc value ends its line in the object",
    arguments: [
      "a = {}\n",
      "a = { hat = \"derby\" }\n",
      "a = { hat = \"derby\", cat = \"calico\" }\n",
      "a = {\n  hat = \"derby\"\n}\n",
    ])
  func setItemHeredoc(_ source: String) throws {
    let text = CtyValue.string("p\nq\n")
    // setObjectItem checks that the result parses.
    let got = try setObjectItem(source) { object in
      try object.setItem("hat", value: text)
      try object.setItem("dog", value: text)
      try object.setItem("cow", value: .string("moo"))
    }
    let (file, _) = HCLSyntax.parseConfiguration(Array(got.utf8), filename: "").pair
    let (attributes, _) = file.body.attributesOnly().pair
    let (value, diagnostics) = try #require(attributes["a"]).expression.evaluate().pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value.attribute(named: "hat") == text, "\(got)")
    #expect(value.attribute(named: "dog") == text, "\(got)")
    #expect(value.attribute(named: "cow") == .string("moo"), "\(got)")
  }

  @Test("A heredoc value set in a one-line object")
  func setItemHeredocLayout() throws {
    let got = try setObjectItem("a = { hat = \"derby\", cat = \"calico\" }\n") { object in
      try object.setItem("hat", value: .string("p\nq\n"))
    }
    // The closing marker must end its line, and a line cannot start with
    // a comma, so the newline replaces the comma.
    #expect(got == "a = { hat = <<EOT\np\nq\nEOT\ncat = \"calico\" }\n")
  }

  #if !os(WASI)
    @Test("TestInTreeAssertUnattached_afterAppend")
    func assertUnattachedAfterAppend() async throws {
      let expression = try HCLWrite.Expression(literal: .string("bowler"))
      let parent = HCLWrite.NodeList()
      parent.append(expression)
      #expect(expression.parent != nil, "parent was not recorded when the expression was attached")
      await #expect(processExitsWith: .failure) {
        let expression = try HCLWrite.Expression(literal: .string("bowler"))
        let parent = HCLWrite.NodeList()
        parent.append(expression)
        expression.assertUnattached()
      }
    }
  #endif
}
