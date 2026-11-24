import Cty
import HCL
import Testing

// Internal declaration used: HCLWrite.format(_: TokenSequence), because the
// tests format the tokens of the file in place before they compare them.
@testable import HCLWrite

struct SetAttributeValueCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var name: String
  var val: CtyValue
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct SetAttributeTraversalCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var name: String
  var trav: String
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct SetAttributeRawCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var name: String
  var tokens: [TokenFixture]
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct ConfigCase: Sendable, CustomTestStringConvertible {
  var id: String
  var config: String
  var want: String
  var testDescription: String { id }
}

struct SetAttributeValueInBlockCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var typeName: String
  var labels: [String]
  var attr: String
  var val: CtyValue
  var want: String
  var testDescription: String { id }
}

struct SetAttributeValueInNestedBlockCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var parentTypeName: String
  var childTypeName: String
  var attr: String
  var val: CtyValue
  var want: String
  var testDescription: String { id }
}

struct RemoveAttributeCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var name: String
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct RenameAttributeCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var oldName: String
  var newName: String
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct AppendBlockCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var blockType: String
  var labels: [String]
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct RemoveNewlineBeforeBlockCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var blockType: String
  var wantReturnValue: Bool
  var want: [TokenFixture]
  var testDescription: String { id }
}

/// The tokens of the file, formatted.
func formattedTokens(_ file: HCLWrite.File) -> HCLWrite.TokenSequence {
  var tokens = file.tokens
  HCLWrite.format(&tokens)
  return tokens
}

@Suite struct HCLWriteASTBodyEditTests {
  @Test("TestBodySetAttributeValue", arguments: setAttributeValueCases)
  func setAttributeValue(_ test: SetAttributeValueCase) throws {
    let file = try mustParseConfig(test.src)
    try file.body.setAttribute(test.name, value: test.val)
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestBodySetAttributeTraversal", arguments: setAttributeTraversalCases)
  func setAttributeTraversal(_ test: SetAttributeTraversalCase) throws {
    let file = try mustParseConfig(test.src)
    let (traversal, diagnostics) = HCLSyntax.parseAbsoluteTraversal(
      Array(test.trav.utf8), filename: ""
    ).pair
    try #require(diagnostics.isEmpty, "\(diagnostics)")
    file.body.setAttribute(test.name, traversal: try #require(traversal))
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test(
    "TestBodySetAttributeTraversal_ReturnsTheAttribute",
    arguments: setAttributeTraversalReturnsCases)
  func setAttributeTraversalReturnsTheAttribute(_ test: ConfigCase) throws {
    let file = try mustParseConfig(test.config)
    let traversal: HCLTraversal = HCLTraversal(
      "the", path: [.attribute("loneliest"), .attribute("number")])
    let attribute = file.body.setAttribute("one", traversal: traversal)
    #expect(text(attribute.tokens) == test.want)
  }

  @Test("TestBodySetAttributeRaw", arguments: setAttributeRawCases)
  func setAttributeRaw(_ test: SetAttributeRawCase) throws {
    let file = try mustParseConfig(test.src)
    file.body.setAttribute(test.name, rawTokens: tokens(test.tokens))
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestBodySetAttributeRaw_ReturnsTheAttribute", arguments: setAttributeRawReturnsCases)
  func setAttributeRawReturnsTheAttribute(_ test: ConfigCase) throws {
    let file = try mustParseConfig(test.config)
    let attribute = file.body.setAttribute(
      "one", rawTokens: try HCLWrite.TokenSequence(literal: .string("the loneliest number")))
    #expect(text(attribute.tokens) == test.want)
  }

  @Test(
    "TestBodySetAttributeValue_ReturnsTheAttribute", arguments: setAttributeValueReturnsCases)
  func setAttributeValueReturnsTheAttribute(_ test: ConfigCase) throws {
    let file = try mustParseConfig(test.config)
    let attribute = try file.body.setAttribute("one", value: .string("the loneliest number"))
    #expect(text(attribute.tokens) == test.want)
  }

  @Test("TestBodySetAttributeValueInBlock", arguments: setAttributeValueInBlockCases)
  func setAttributeValueInBlock(_ test: SetAttributeValueInBlockCase) throws {
    let file = try mustParseConfig(test.src)
    let block = try #require(
      file.body.firstBlock(type: test.typeName, labels: test.labels))
    try block.body.setAttribute(test.attr, value: test.val)
    #expect(text(formattedTokens(file)) == test.want)
  }

  @Test("TestBodySetAttributeValueInNestedBlock", arguments: setAttributeValueInNestedBlockCases)
  func setAttributeValueInNestedBlock(_ test: SetAttributeValueInNestedBlockCase) throws {
    let file = try mustParseConfig(test.src)
    let parent = try #require(file.body.firstBlock(type: test.parentTypeName, labels: []))
    let child = try #require(parent.body.firstBlock(type: test.childTypeName, labels: []))
    try child.body.setAttribute(test.attr, value: test.val)
    #expect(text(formattedTokens(file)) == test.want)
  }

  @Test("TestBodyRemoveAttribute", arguments: removeAttributeCases)
  func removeAttribute(_ test: RemoveAttributeCase) throws {
    let file = try mustParseConfig(test.src)
    file.body.removeAttribute(named: test.name)
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestBodyRenameAttribute", arguments: renameAttributeCases)
  func renameAttribute(_ test: RenameAttributeCase) throws {
    let file = try mustParseConfig(test.src)
    let oldExists = file.body.attribute(named: test.oldName) != nil
    let newExists = file.body.attribute(named: test.newName) != nil
    let shouldSucceed = oldExists && !newExists
    let success = file.body.renameAttribute(named: test.oldName, to: test.newName)
    #expect(describe(formattedTokens(file)) == describe(test.want))
    #expect(success == shouldSucceed)
  }

  @Test("TestBodyAppendBlock", arguments: appendBlockCases)
  func appendBlock(_ test: AppendBlockCase) throws {
    let file = try mustParseConfig(test.src)
    file.body.appendBlock(type: test.blockType, labels: test.labels)
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestBodyRemoveBlock")
  func remove() throws {
    let source = "a = 1\n\n# Foo\nfoo {\n  b = 1\n}\nfoo {\n  b = 2\n}\nbar {}"
    let file = try mustParseConfig(source)
    let body = file.body

    // Removes the first block.
    var block = try #require(body.firstBlock(type: "foo", labels: []))
    #expect(body.remove(block))
    #expect(describe(formattedTokens(file)) == describe(removeBlockWants[0]))

    // Removes the second block.
    block = try #require(body.firstBlock(type: "foo", labels: []))
    #expect(body.remove(block))
    #expect(describe(formattedTokens(file)) == describe(removeBlockWants[1]))
  }

  @Test("TestBodyRemoveNewlineBeforeBlock", arguments: removeNewlineBeforeBlockCases)
  func removeNewline(_ test: RemoveNewlineBeforeBlockCase) throws {
    let file = try mustParseConfig(trimSpace(test.src))
    let block = try #require(file.body.firstBlock(type: test.blockType, labels: []))
    let removed = file.body.removeNewline(before: block)
    #expect(removed == test.wantReturnValue)
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test func lookupFollowsEachEdit() throws {
    let file = try mustParseConfig("# First\na = 1 # one\nb = 2\nblock {}\nc = 3\n")
    let body = file.body
    let a = try #require(body.attribute(named: "a"))

    // A name that is in use stays with its attribute.
    #expect(!body.renameAttribute(named: "a", to: "b"))
    #expect(body.attribute(named: "a") === a)
    #expect(text(try #require(body.attribute(named: "b")).expression.tokens).contains("2"))

    #expect(body.renameAttribute(named: "a", to: "z"))
    #expect(body.attribute(named: "a") == nil)
    #expect(body.attribute(named: "z") === a)

    #expect(try body.setAttribute("z", value: 10) === a)
    #expect(body.attribute(named: "z") === a)

    // The old name is free again.
    let added = try body.setAttribute("a", value: 4)
    #expect(added !== a)
    #expect(body.attribute(named: "a") === added)

    #expect(body.removeAttribute(named: "b") != nil)
    #expect(body.attribute(named: "b") == nil)
    #expect(body.removeAttribute(named: "b") == nil)
    #expect(
      String(decoding: file.bytes, as: UTF8.self)
        == "# First\nz = 10 # one\nblock {}\nc = 3\na = 4\n")

    body.clear()
    #expect(body.attribute(named: "z") == nil)
    try body.setAttribute("z", value: 5)
    #expect(String(decoding: file.bytes, as: UTF8.self) == "z = 5\n")
  }

  @Test func namesWithOtherBytesAreOtherAttributes() throws {
    let file = HCLWrite.File()
    let precomposed = try file.body.setAttribute("\u{e9}", value: 1)
    #expect(file.body.attribute(named: "e\u{301}") == nil)
    let decomposed = try file.body.setAttribute("e\u{301}", value: 2)
    #expect(precomposed !== decomposed)
    #expect(file.body.attribute(named: "\u{e9}") === precomposed)
    #expect(file.body.attribute(named: "e\u{301}") === decomposed)
    file.body.removeAttribute(named: "\u{e9}")
    #expect(file.bytes == Array("e\u{301} = 2\n".utf8))
  }

  // Go HCL loses the rest of the body when the tokens before the
  // block are the first item, and Bytes gives "\n\n". This keeps it, on
  // purpose.
  @Test func removeNewlineBeforeTheFirstBlockKeepsTheBody() throws {
    let file = try mustParseConfig("\n\nblock {}\na = 1\n")
    let block = try #require(file.body.firstBlock(type: "block", labels: []))
    #expect(file.body.removeNewline(before: block))
    #expect(String(decoding: file.bytes, as: UTF8.self) == "\nblock {}\na = 1\n")
  }
}
