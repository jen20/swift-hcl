// Helpers for the tests of the native syntax.

import HCL
import Testing

/// Bytes written as a string literal, or as an array literal for bytes that
/// are not valid UTF-8.
struct TestBytes: ExpressibleByStringLiteral, ExpressibleByArrayLiteral, Sendable,
  CustomStringConvertible
{
  var bytes: [UInt8]

  init(stringLiteral value: String) {
    bytes = Array(value.utf8)
  }

  init(arrayLiteral elements: UInt8...) {
    bytes = elements
  }

  var description: String {
    String(decoding: bytes, as: UTF8.self)
  }
}

/// A token in the file "", from its type, bytes and positions.
func tok(
  _ type: HCLSyntax.TokenType, _ bytes: TestBytes,
  _ startByte: Int, _ startLine: Int, _ startColumn: Int,
  _ endByte: Int, _ endLine: Int, _ endColumn: Int
) -> HCLSyntax.Token {
  HCLSyntax.Token(
    type: type, bytes: bytes.bytes[...],
    range: HCLRange(
      filename: "",
      start: HCLPosition(line: startLine, column: startColumn, byte: startByte),
      end: HCLPosition(line: endLine, column: endColumn, byte: endByte)))
}

/// A case of a scanner test: the subtest name, the input and the
/// tokens that the scanner must give.
struct ScanTokensCase: Sendable, CustomTestStringConvertible {
  var id: String
  var input: TestBytes
  var want: [HCLSyntax.Token]

  init(_ id: String, _ input: TestBytes, _ want: [HCLSyntax.Token]) {
    self.id = id
    self.input = input
    self.want = want
  }

  var testDescription: String { id }
}

/// A range from its positions, in the order of ``tok(_:_:_:_:_:_:_:_:)``:
/// start byte, line and column, then end byte, line and column.
func rg(
  _ startByte: Int, _ startLine: Int, _ startColumn: Int,
  _ endByte: Int, _ endLine: Int, _ endColumn: Int, file: String = ""
) -> HCLRange {
  HCLRange(
    filename: file,
    start: HCLPosition(line: startLine, column: startColumn, byte: startByte),
    end: HCLPosition(line: endLine, column: endColumn, byte: endByte))
}

/// A case of a parser test: the subtest name, the input, the number
/// of diagnostics and the syntax tree that the parser must give.
struct ParseCase<Tree: Sendable>: Sendable, CustomTestStringConvertible {
  var id: String
  var input: String
  var diagnosticCount: Int
  var want: Tree

  init(_ id: String, _ input: String, _ diagnosticCount: Int, _ want: Tree) {
    self.id = id
    self.input = input
    self.diagnosticCount = diagnosticCount
    self.want = want
  }

  var testDescription: String { id }
}
