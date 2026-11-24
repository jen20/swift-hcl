import HCL
import Testing

// Internal declarations used: HCLWrite.linesForFormat and
// HCLWrite.FormatLine, because the test checks how the formatter splits
// tokens into lines and cells, which the public interface does not show.
@testable import HCLWrite

/// A line with the tokens of each cell, in place of the index ranges of
/// ``HCLWrite/FormatLine``, so that the cases read as tokens.
private struct Line: Equatable {
  var lead: HCLWrite.TokenSequence
  var assign: HCLWrite.TokenSequence?
  var comment: HCLWrite.TokenSequence?

  init(
    lead: HCLWrite.TokenSequence, assign: HCLWrite.TokenSequence? = nil,
    comment: HCLWrite.TokenSequence? = nil
  ) {
    self.lead = lead
    self.assign = assign
    self.comment = comment
  }

  init(_ line: HCLWrite.FormatLine, in tokens: HCLWrite.TokenSequence) {
    self.init(
      lead: .init(tokens[line.lead]), assign: line.assign.map { .init(tokens[$0]) },
      comment: line.comment.map { .init(tokens[$0]) })
  }
}

private func token(_ type: HCLSyntax.TokenType, _ bytes: String = "") -> HCLWrite.Token {
  HCLWrite.Token(type: type, bytes: Array(bytes.utf8))
}

private struct LinesCase: Sendable {
  var tokens: @Sendable () -> HCLWrite.TokenSequence
  var want: @Sendable () -> [Line]
}

private let linesCases: [LinesCase] = [
  LinesCase(
    tokens: { [token(.endOfFile)] },
    want: { [Line(lead: [])] }),
  LinesCase(
    tokens: { [token(.identifier), token(.endOfFile)] },
    want: { [Line(lead: [token(.identifier)])] }),
  LinesCase(
    tokens: { [token(.identifier), token(.newline), token(.numberLiteral), token(.endOfFile)] },
    want: {
      [
        Line(lead: [token(.identifier), token(.newline)]),
        Line(lead: [token(.numberLiteral)]),
      ]
    }),
  LinesCase(
    tokens: {
      [token(.identifier), token(.comment, "#foo\n"), token(.numberLiteral), token(.endOfFile)]
    },
    want: {
      [
        Line(lead: [token(.identifier)], comment: [token(.comment, "#foo\n")]),
        Line(lead: [token(.numberLiteral)]),
      ]
    }),
  LinesCase(
    tokens: { [token(.identifier), token(.equal), token(.numberLiteral), token(.endOfFile)] },
    want: {
      [Line(lead: [token(.identifier)], assign: [token(.equal), token(.numberLiteral)])]
    }),
  LinesCase(
    tokens: {
      [
        token(.identifier), token(.equal), token(.numberLiteral), token(.comment, "#foo\n"),
        token(.endOfFile),
      ]
    },
    want: {
      [
        Line(
          lead: [token(.identifier)], assign: [token(.equal), token(.numberLiteral)],
          comment: [token(.comment, "#foo\n")]),
        Line(lead: []),
      ]
    }),
  LinesCase(
    // A comment goes into a comment cell only if it is after some
    // non-comment tokens, since whole-line comments must stay flush with
    // the indent level.
    tokens: { [token(.comment, "#foo\n"), token(.endOfFile)] },
    want: {
      [
        Line(lead: [token(.comment, "#foo\n")]),
        Line(lead: []),
      ]
    }),
]

@Suite struct HCLWriteFormatLinesTests {
  @Test("TestLinesForFormat", arguments: linesCases.indices)
  func linesForFormat(_ index: Int) {
    let test = linesCases[index]
    let tokens = test.tokens()
    let got = HCLWrite.linesForFormat(tokens).map { Line($0, in: tokens) }
    #expect(got == test.want())
  }
}
