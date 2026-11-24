// Tests of native HCL literal generation and round trips.

import Cty
import HCL
import HCLWrite
import Testing

/// The source of a new file with one attribute `v` set to the value.
private func source(_ value: CtyValue) throws -> String {
  let file = HCLWrite.File()
  try file.body.setAttribute("v", value: value)
  return String(decoding: file.bytes, as: UTF8.self)
}

/// The value of attribute `v` after the native syntax parser reads the
/// source.
private func parsedValue(_ source: String) throws -> CtyValue {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "t.hcl").pair
  try #require(diagnostics.isEmpty, "\(diagnostics)")
  let (attributes, attributeDiagnostics) = file.body.attributesOnly().pair
  try #require(attributeDiagnostics.isEmpty, "\(attributeDiagnostics)")
  let expression = try #require(attributes["v"]).expression
  let (value, valueDiagnostics) = expression.evaluate().pair
  try #require(valueDiagnostics.isEmpty, "\(valueDiagnostics)")
  return value
}

@Test("A string of two or more lines that ends in a newline is a heredoc")
func heredocForMultiLineString() throws {
  let value = CtyValue.string("hello\nworld\n")
  #expect(try source(value) == "v = <<EOT\nhello\nworld\nEOT\n")
  #expect(try parsedValue(source(value)) == value)
}

@Test(
  "Other strings are quoted strings",
  arguments: [
    "", "one line", "one line\n", "no newline\nat the end", "carriage\r\nreturn\r\n",
    "bell\u{7}\nchar\n",
  ])
func quotedForOtherStrings(_ string: String) throws {
  let value = CtyValue.string(string)
  #expect(try source(value).hasPrefix("v = \""))
  #expect(try parsedValue(source(value)) == value)
}

@Test("A heredoc keeps tabs, quotes and backslashes, and escapes template sequences")
func heredocEscapes() throws {
  let value = CtyValue.string("\ta \"b\" \\n\n${c} %{d} $e\n")
  #expect(try source(value) == "v = <<EOT\n\ta \"b\" \\n\n$${c} %%{d} $e\nEOT\n")
  #expect(try parsedValue(source(value)) == value)
}

@Test("The marker of a heredoc is not a line of the string")
func heredocMarkerAvoidsLines() throws {
  let value = CtyValue.string("EOT\n  EOT1 \nEOT2x\n")
  #expect(try source(value) == "v = <<EOT2\nEOT\n  EOT1 \nEOT2x\nEOT2\n")
  #expect(try parsedValue(source(value)) == value)
}

@Test("A heredoc in a collection or structure ends its line")
func heredocInCollections() throws {
  let text = CtyValue.string("a\nb\n")
  // The parser reads a list as a tuple and a map as an object.
  let cases: [(value: CtyValue, parsed: CtyValue)] = try [
    (.tuple([text, .string("x"), text]), .tuple([text, .string("x"), text])),
    (.list([text]), .tuple([text])),
    (
      .object(["k": text, "key with spaces": .string("y")]),
      .object(["k": text, "key with spaces": .string("y")])
    ),
    (.map(["a\nb\n": text]), .object(["a\nb\n": text])),
    (
      .object(["o": .tuple([.object(["p": text])])]),
      .object(["o": .tuple([.object(["p": text])])])
    ),
  ]
  for (value, parsed) in cases {
    #expect(try parsedValue(source(value)) == parsed, "\(value)")
  }
  #expect(try source(.tuple([text, .string("x")])) == "v = [<<EOT\na\nb\nEOT\n, \"x\"]\n")
}

@Test("Block labels, object keys and traversal indexes stay quoted")
func quotedLabelsKeysAndIndexes() {
  let text = "a\nb\n"
  let file = HCLWrite.File()
  file.body.appendBlock(type: "b", labels: [text])
  #expect(String(decoding: file.bytes, as: UTF8.self) == "b \"a\\nb\\n\" {\n}\n")
  let tokens = HCLWrite.TokenSequence(HCLTraversal("r", path: [.index(.string(text))]))
  #expect(String(decoding: tokens.bytes, as: UTF8.self) == "r[\"a\\nb\\n\"]")
}

@Test("An expression from a traversal quotes a string index of more lines")
func traversalExpressionQuotesIndex() throws {
  let file = HCLWrite.File()
  file.body.setAttribute("v", traversal: HCLTraversal("r", path: [.index(.string("p\nq\n"))]))
  let text = String(decoding: file.bytes, as: UTF8.self)
  #expect(text == "v = r[\"p\\nq\\n\"]\n")
  let (_, diagnostics) = HCLSyntax.parseConfiguration(file.bytes, filename: "t.hcl").pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
}

@Test("A tuple or call with a heredoc element ends the heredoc line")
func heredocInTupleAndCall() throws {
  let element = try HCLWrite.TokenSequence(literal: .string("a\nb\n"))
  let tuple = HCLWrite.TokenSequence.tuple([
    element, try HCLWrite.TokenSequence(literal: .number(1)),
  ])
  #expect(String(decoding: tuple.bytes, as: UTF8.self) == "[<<EOT\na\nb\nEOT\n, 1]")
  let call = HCLWrite.TokenSequence.call("f", element)
  #expect(String(decoding: call.bytes, as: UTF8.self) == "f(<<EOT\na\nb\nEOT\n)")
}

@Test func objectWithForKey() throws {
  let value = CtyValue.object(["for": .number(7)])
  #expect(try parsedValue(source(value)) == value)
}
