// More tests of the scanners. These cases pin the parts of the scanner
// behavior that the other tests do not cover. The expected tokens are
// those of Go HCL at the pinned version.

import Testing

// Internal declarations used: HCLSyntax.scanTokens, HCLSyntax.ScanMode and
// HCLSyntax.scanStringLit, the scanners under test. The tests call them
// directly.
@testable import HCL

private let normalCases: [ScanTokensCase] = [
  ScanTokensCase(
    "normal",
    "\"$x\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "$", 1, 1, 2, 2, 1, 3),
      tok(.quotedLiteral, "x", 2, 1, 3, 3, 1, 4),
      tok(.closeQuote, "\"", 3, 1, 4, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"$",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.invalid, "$", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"a$\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "a", 1, 1, 2, 2, 1, 3),
      tok(.quotedLiteral, "$", 2, 1, 3, 3, 1, 4),
      tok(.closeQuote, "\"", 3, 1, 4, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"$${x}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "$${", 1, 1, 2, 4, 1, 5),
      tok(.quotedLiteral, "x}", 4, 1, 5, 6, 1, 7),
      tok(.closeQuote, "\"", 6, 1, 7, 7, 1, 8),
      tok(.endOfFile, "", 7, 1, 8, 7, 1, 8),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"%%{~\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "%%{~", 1, 1, 2, 5, 1, 6),
      tok(.closeQuote, "\"", 5, 1, 6, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n$x\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "$x", 6, 2, 1, 8, 2, 3),
      tok(.stringLiteral, "\n", 8, 2, 3, 9, 3, 1),
      tok(.closeHeredoc, "EOT", 9, 3, 1, 12, 3, 4),
      tok(.newline, "\n", 12, 3, 4, 13, 4, 1),
      tok(.endOfFile, "", 13, 4, 1, 13, 4, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n$\n\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "$\n", 6, 2, 1, 8, 3, 1),
      tok(.stringLiteral, "\n", 8, 3, 1, 9, 4, 1),
      tok(.closeHeredoc, "EOT", 9, 4, 1, 12, 4, 4),
      tok(.newline, "\n", 12, 4, 4, 13, 5, 1),
      tok(.endOfFile, "", 13, 5, 1, 13, 5, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n$x\r\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "$x", 6, 2, 1, 8, 2, 3),
      tok(.stringLiteral, "\r\n", 8, 2, 3, 10, 3, 1),
      tok(.closeHeredoc, "EOT", 10, 3, 1, 13, 3, 4),
      tok(.newline, "\n", 13, 3, 4, 14, 4, 1),
      tok(.endOfFile, "", 14, 4, 1, 14, 4, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n$\r\n\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "$\r", 6, 2, 1, 8, 2, 3),
      tok(.stringLiteral, "\n", 8, 2, 3, 9, 3, 1),
      tok(.stringLiteral, "\n", 9, 3, 1, 10, 4, 1),
      tok(.closeHeredoc, "EOT", 10, 4, 1, 13, 4, 4),
      tok(.newline, "\n", 13, 4, 4, 14, 5, 1),
      tok(.endOfFile, "", 14, 5, 1, 14, 5, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n\rfoo\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.invalid, "\rfoo\nEOT\n", 6, 2, 1, 15, 4, 1),
      tok(.endOfFile, "", 15, 4, 1, 15, 4, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\nfoo\r",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "foo", 6, 2, 1, 9, 2, 4),
      tok(.invalid, "\r", 9, 2, 4, 10, 2, 5),
      tok(.endOfFile, "", 10, 2, 5, 10, 2, 5),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n$${\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "$${\n", 6, 2, 1, 10, 3, 1),
      tok(.closeHeredoc, "EOT", 10, 3, 1, 13, 3, 4),
      tok(.newline, "\n", 13, 3, 4, 14, 4, 1),
      tok(.endOfFile, "", 14, 4, 1, 14, 4, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<-EOT\n  EOT\r\n",
    [
      tok(.openHeredoc, "<<-EOT\n", 0, 1, 1, 7, 2, 1),
      tok(.closeHeredoc, "  EOT", 7, 2, 1, 12, 2, 6),
      tok(.newline, "\r\n", 12, 2, 6, 14, 3, 1),
      tok(.endOfFile, "", 14, 3, 1, 14, 3, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n${a}EOT\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.templateInterpolation, "${", 6, 2, 1, 8, 2, 3),
      tok(.identifier, "a", 8, 2, 3, 9, 2, 4),
      tok(.templateSequenceEnd, "}", 9, 2, 4, 10, 2, 5),
      tok(.stringLiteral, "EOT\n", 10, 2, 5, 14, 3, 1),
      tok(.closeHeredoc, "EOT", 14, 3, 1, 17, 3, 4),
      tok(.newline, "\n", 17, 3, 4, 18, 4, 1),
      tok(.endOfFile, "", 18, 4, 1, 18, 4, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n  EOT \u{A0}\nx\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.closeHeredoc, "  EOT \u{A0}", 6, 2, 1, 14, 2, 8),
      tok(.newline, "\n", 14, 2, 8, 15, 3, 1),
      tok(.identifier, "x", 15, 3, 1, 16, 3, 2),
      tok(.newline, "\n", 16, 3, 2, 17, 4, 1),
      tok(.endOfFile, "", 17, 4, 1, 17, 4, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT\n%{ if a }EOT%{ endif }\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.templateControl, "%{", 6, 2, 1, 8, 2, 3),
      tok(.identifier, "if", 9, 2, 4, 11, 2, 6),
      tok(.identifier, "a", 12, 2, 7, 13, 2, 8),
      tok(.templateSequenceEnd, "}", 14, 2, 9, 15, 2, 10),
      tok(.stringLiteral, "EOT", 15, 2, 10, 18, 2, 13),
      tok(.templateControl, "%{", 18, 2, 13, 20, 2, 15),
      tok(.identifier, "endif", 21, 2, 16, 26, 2, 21),
      tok(.templateSequenceEnd, "}", 27, 2, 22, 28, 2, 23),
      tok(.stringLiteral, "\n", 28, 2, 23, 29, 3, 1),
      tok(.closeHeredoc, "EOT", 29, 3, 1, 32, 3, 4),
      tok(.newline, "\n", 32, 3, 4, 33, 4, 1),
      tok(.endOfFile, "", 33, 4, 1, 33, 4, 1),
    ]
  ),
  // Go HCL matches identifier characters with byte ranges, and some of the
  // ranges accept bytes that are not valid UTF-8. This scanner decodes each
  // character, so in this case and the next, its tokens differ from those of
  // Go HCL.
  ScanTokensCase(
    "normal",
    [0xC4, 0x41],
    [
      tok(.badUTF8, [0xC4], 0, 1, 1, 1, 1, 2),
      tok(.identifier, "A", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "normal",
    [0x61, 0xC4, 0x22, 0x62],
    [
      tok(.identifier, "a", 0, 1, 1, 1, 1, 2),
      tok(.badUTF8, [0xC4], 1, 1, 2, 2, 1, 3),
      tok(.openQuote, "\"", 2, 1, 3, 3, 1, 4),
      tok(.quotedLiteral, "b", 3, 1, 4, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "normal",
    [0xC0, 0x80, 0xCC, 0x81, 0x20, 0x78],
    [
      tok(.invalid, [0xC0, 0x80], 0, 1, 1, 2, 1, 2),
      tok(.invalid, "\u{301}", 2, 1, 2, 4, 1, 3),
      tok(.identifier, "x", 5, 1, 4, 6, 1, 5),
      tok(.endOfFile, "", 6, 1, 5, 6, 1, 5),
    ]
  ),
  ScanTokensCase(
    "normal",
    [0xED, 0xA0, 0x80, 0x20, 0xE0, 0xA0, 0x20, 0x78],
    [
      tok(.invalid, [0xED, 0xA0, 0x80], 0, 1, 1, 3, 1, 2),
      tok(.badUTF8, [0xE0], 4, 1, 3, 5, 1, 4),
      tok(.badUTF8, [0xA0], 5, 1, 4, 6, 1, 5),
      tok(.identifier, "x", 7, 1, 6, 8, 1, 7),
      tok(.endOfFile, "", 8, 1, 7, 8, 1, 7),
    ]
  ),
  ScanTokensCase(
    "normal",
    "/* abc",
    [
      tok(.slash, "/", 0, 1, 1, 1, 1, 2),
      tok(.star, "*", 1, 1, 2, 2, 1, 3),
      tok(.identifier, "abc", 3, 1, 4, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "normal",
    "/*/ */",
    [
      tok(.comment, "/*/ */", 0, 1, 1, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "normal",
    "# a\r\nb",
    [
      tok(.comment, "# a\r\n", 0, 1, 1, 5, 2, 1),
      tok(.identifier, "b", 5, 2, 1, 6, 2, 2),
      tok(.endOfFile, "", 6, 2, 2, 6, 2, 2),
    ]
  ),
  ScanTokensCase(
    "normal",
    "// a\rb",
    [
      tok(.comment, "// a\rb", 0, 1, 1, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "normal",
    "1..2",
    [
      tok(.numberLiteral, "1..2", 0, 1, 1, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "normal",
    "1.",
    [
      tok(.numberLiteral, "1", 0, 1, 1, 1, 1, 2),
      tok(.dot, ".", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "normal",
    "1e",
    [
      tok(.numberLiteral, "1", 0, 1, 1, 1, 1, 2),
      tok(.identifier, "e", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "normal",
    "1e+5x",
    [
      tok(.numberLiteral, "1e+5", 0, 1, 1, 4, 1, 5),
      tok(.identifier, "x", 4, 1, 5, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "normal",
    "1E-",
    [
      tok(.numberLiteral, "1", 0, 1, 1, 1, 1, 2),
      tok(.identifier, "E-", 1, 1, 2, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "normal",
    "~}",
    [
      tok(.templateSequenceEnd, "~}", 0, 1, 1, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "normal",
    "a ~} b",
    [
      tok(.identifier, "a", 0, 1, 1, 1, 1, 2),
      tok(.templateSequenceEnd, "~}", 2, 1, 3, 4, 1, 5),
      tok(.identifier, "b", 5, 1, 6, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "normal",
    "{ } }",
    [
      tok(.openBrace, "{", 0, 1, 1, 1, 1, 2),
      tok(.closeBrace, "}", 2, 1, 3, 3, 1, 4),
      tok(.closeBrace, "}", 4, 1, 5, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"${\"${a}\"}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.openQuote, "\"", 3, 1, 4, 4, 1, 5),
      tok(.templateInterpolation, "${", 4, 1, 5, 6, 1, 7),
      tok(.identifier, "a", 6, 1, 7, 7, 1, 8),
      tok(.templateSequenceEnd, "}", 7, 1, 8, 8, 1, 9),
      tok(.closeQuote, "\"", 8, 1, 9, 9, 1, 10),
      tok(.templateSequenceEnd, "}", 9, 1, 10, 10, 1, 11),
      tok(.closeQuote, "\"", 10, 1, 11, 11, 1, 12),
      tok(.endOfFile, "", 11, 1, 12, 11, 1, 12),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"${ { } }\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.openBrace, "{", 4, 1, 5, 5, 1, 6),
      tok(.closeBrace, "}", 6, 1, 7, 7, 1, 8),
      tok(.templateSequenceEnd, "}", 8, 1, 9, 9, 1, 10),
      tok(.closeQuote, "\"", 9, 1, 10, 10, 1, 11),
      tok(.endOfFile, "", 10, 1, 11, 10, 1, 11),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"${ ~} x\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.templateSequenceEnd, "~}", 4, 1, 5, 6, 1, 7),
      tok(.quotedLiteral, " x", 6, 1, 7, 8, 1, 9),
      tok(.closeQuote, "\"", 8, 1, 9, 9, 1, 10),
      tok(.endOfFile, "", 9, 1, 10, 9, 1, 10),
    ]
  ),
  ScanTokensCase(
    "normal",
    "\"\\\n\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.invalid, "\\", 1, 1, 2, 2, 1, 3),
      tok(.quotedNewline, "\n", 2, 1, 3, 3, 2, 1),
      tok(.closeQuote, "\"", 3, 2, 1, 4, 2, 2),
      tok(.endOfFile, "", 4, 2, 2, 4, 2, 2),
    ]
  ),
  ScanTokensCase(
    "normal",
    [0x22, 0xE0, 0xA0, 0x22],
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.badUTF8, [0xE0], 1, 1, 2, 2, 1, 3),
      tok(.badUTF8, [0xA0], 2, 1, 3, 3, 1, 4),
      tok(.closeQuote, "\"", 3, 1, 4, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  // The tokens differ from those of Go HCL, because 0xC4 is not valid
  // UTF-8. See the case of [0xC4, 0x41].
  ScanTokensCase(
    "normal",
    [0x3C, 0x3C, 0x41, 0xC4, 0x0D, 0x0A],
    [
      tok(.lessThan, "<", 0, 1, 1, 1, 1, 2),
      tok(.lessThan, "<", 1, 1, 2, 2, 1, 3),
      tok(.identifier, "A", 2, 1, 3, 3, 1, 4),
      tok(.badUTF8, [0xC4], 3, 1, 4, 4, 1, 5),
      tok(.newline, "\r\n", 4, 1, 5, 6, 2, 1),
      tok(.endOfFile, "", 6, 2, 1, 6, 2, 1),
    ]
  ),
  ScanTokensCase(
    "normal",
    "<<EOT",
    [
      tok(.lessThan, "<", 0, 1, 1, 1, 1, 2),
      tok(.lessThan, "<", 1, 1, 2, 2, 1, 3),
      tok(.identifier, "EOT", 2, 1, 3, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "normal",
    "a\r",
    [
      tok(.identifier, "a", 0, 1, 1, 1, 1, 2),
      tok(.invalid, "\r", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "normal",
    "...",
    [
      tok(.ellipsis, "...", 0, 1, 1, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "normal",
    "..",
    [
      tok(.dot, ".", 0, 1, 1, 1, 1, 2),
      tok(.dot, ".", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
]

private let templateCases: [ScanTokensCase] = [
  ScanTokensCase(
    "template",
    "$x\n",
    [
      tok(.stringLiteral, "$x", 0, 1, 1, 2, 1, 3),
      tok(.stringLiteral, "\n", 2, 1, 3, 3, 2, 1),
      tok(.endOfFile, "", 3, 2, 1, 3, 2, 1),
    ]
  ),
  ScanTokensCase(
    "template",
    "$\n",
    [
      tok(.stringLiteral, "$", 0, 1, 1, 1, 1, 2),
      tok(.stringLiteral, "\n", 1, 1, 2, 2, 2, 1),
      tok(.endOfFile, "", 2, 2, 1, 2, 2, 1),
    ]
  ),
  ScanTokensCase(
    "template",
    "$\r\n",
    [
      tok(.stringLiteral, "$\r", 0, 1, 1, 2, 1, 3),
      tok(.stringLiteral, "\n", 2, 1, 3, 3, 2, 1),
      tok(.endOfFile, "", 3, 2, 1, 3, 2, 1),
    ]
  ),
  ScanTokensCase(
    "template",
    "$\n\n",
    [
      tok(.stringLiteral, "$\n", 0, 1, 1, 2, 2, 1),
      tok(.stringLiteral, "\n", 2, 2, 1, 3, 3, 1),
      tok(.endOfFile, "", 3, 3, 1, 3, 3, 1),
    ]
  ),
  ScanTokensCase(
    "template",
    "$x\r",
    [
      tok(.stringLiteral, "$x", 0, 1, 1, 2, 1, 3),
      tok(.stringLiteral, "\r", 2, 1, 3, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "template",
    "$\rb",
    [
      tok(.stringLiteral, "$", 0, 1, 1, 1, 1, 2),
      tok(.stringLiteral, "\rb", 1, 1, 2, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "template",
    "a\rb",
    [
      tok(.stringLiteral, "a", 0, 1, 1, 1, 1, 2),
      tok(.stringLiteral, "\rb", 1, 1, 2, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "template",
    "$",
    [
      tok(.stringLiteral, "$", 0, 1, 1, 1, 1, 2),
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]
  ),
  ScanTokensCase(
    "template",
    "%",
    [
      tok(.stringLiteral, "%", 0, 1, 1, 1, 1, 2),
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]
  ),
  ScanTokensCase(
    "template",
    "${a}$",
    [
      tok(.templateInterpolation, "${", 0, 1, 1, 2, 1, 3),
      tok(.identifier, "a", 2, 1, 3, 3, 1, 4),
      tok(.templateSequenceEnd, "}", 3, 1, 4, 4, 1, 5),
      tok(.stringLiteral, "$", 4, 1, 5, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "template",
    "${a",
    [
      tok(.templateInterpolation, "${", 0, 1, 1, 2, 1, 3),
      tok(.identifier, "a", 2, 1, 3, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "template",
    "%{if a}b%{endif}",
    [
      tok(.templateControl, "%{", 0, 1, 1, 2, 1, 3),
      tok(.identifier, "if", 2, 1, 3, 4, 1, 5),
      tok(.identifier, "a", 5, 1, 6, 6, 1, 7),
      tok(.templateSequenceEnd, "}", 6, 1, 7, 7, 1, 8),
      tok(.stringLiteral, "b", 7, 1, 8, 8, 1, 9),
      tok(.templateControl, "%{", 8, 1, 9, 10, 1, 11),
      tok(.identifier, "endif", 10, 1, 11, 15, 1, 16),
      tok(.templateSequenceEnd, "}", 15, 1, 16, 16, 1, 17),
      tok(.endOfFile, "", 16, 1, 17, 16, 1, 17),
    ]
  ),
  ScanTokensCase(
    "template",
    "${\"$\"}",
    [
      tok(.templateInterpolation, "${", 0, 1, 1, 2, 1, 3),
      tok(.openQuote, "\"", 2, 1, 3, 3, 1, 4),
      tok(.quotedLiteral, "$", 3, 1, 4, 4, 1, 5),
      tok(.closeQuote, "\"", 4, 1, 5, 5, 1, 6),
      tok(.templateSequenceEnd, "}", 5, 1, 6, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "template",
    "$${~\n",
    [
      tok(.stringLiteral, "$${~\n", 0, 1, 1, 5, 2, 1),
      tok(.endOfFile, "", 5, 2, 1, 5, 2, 1),
    ]
  ),
]

private let identOnlyCases: [ScanTokensCase] = [
  ScanTokensCase(
    "identOnly",
    "a b",
    [
      tok(.identifier, "a", 0, 1, 1, 1, 1, 2),
      tok(.invalid, " ", 1, 1, 2, 2, 1, 3),
      tok(.identifier, "b", 2, 1, 3, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "identOnly",
    "a-b_c",
    [
      tok(.identifier, "a-b_c", 0, 1, 1, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "identOnly",
    [0xFF],
    [
      tok(.badUTF8, [0xFF], 0, 1, 1, 1, 1, 2),
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]
  ),
  ScanTokensCase(
    "identOnly",
    "é",
    [
      tok(.identifier, "é", 0, 1, 1, 2, 1, 2),
      tok(.endOfFile, "", 2, 1, 2, 2, 1, 2),
    ]
  ),
]

private let stringLitCases:
  [(input: TestBytes, wantQuoted: [TestBytes], wantUnquoted: [TestBytes])] = [
    ([0x5C, 0xC3, 0x28], [[0x5C, 0xC3], "("], [[0x5C, 0xC3, 0x28]]),
    ([0x5C, 0xC3], [[0x5C, 0xC3], ""], [[0x5C, 0xC3]]),
    (
      [0x61, 0x5C, 0xE0, 0xA0, 0x62], ["a", [0x61, 0x5C, 0xE0, 0xA0], "b"],
      [[0x61, 0x5C, 0xE0, 0xA0, 0x62]]
    ),
    ("\\", ["\\"], ["\\"]),
    ([0x5C, 0xFF], ["\\", [0xFF]], [[0x5C, 0xFF]]),
    ("$$$", ["$$", "$"], ["$$", "$"]),
    ("%%%{", ["%%", "%", "{"], ["%%", "%", "{"]),
    ("\r\r\n", ["\r", "\r\n"], ["\r", "\r\n"]),
    ("a\\u12g", ["a", "\\u12", "g"], ["a\\u12g"]),
    ("\\U123456789", ["\\U12345678", "9"], ["\\U123456789"]),
    ("\\\n", ["\\\n"], ["\\", "\n"]),
    ("a\\é", ["a", "\\é"], ["a\\é"]),
  ]

private func scan(_ input: [UInt8], _ mode: HCLSyntax.ScanMode) -> [HCLSyntax.Token] {
  HCLSyntax.scanTokens(input, filename: "", start: .initial, mode: mode)
}

@Suite struct HCLSyntaxScannerTests {
  @Test(arguments: normalCases)
  func normal(_ testCase: ScanTokensCase) {
    #expect(scan(testCase.input.bytes, .normal) == testCase.want)
  }

  @Test(arguments: templateCases)
  func template(_ testCase: ScanTokensCase) {
    #expect(scan(testCase.input.bytes, .template) == testCase.want)
  }

  @Test(arguments: identOnlyCases)
  func identOnly(_ testCase: ScanTokensCase) {
    #expect(scan(testCase.input.bytes, .identifierOnly) == testCase.want)
  }

  @Test(arguments: stringLitCases)
  func stringLiteral(
    _ testCase: (input: TestBytes, wantQuoted: [TestBytes], wantUnquoted: [TestBytes])
  ) {
    let quoted = HCLSyntax.scanStringLit(testCase.input.bytes, quoted: true).map { Array($0) }
    let unquoted = HCLSyntax.scanStringLit(testCase.input.bytes, quoted: false).map { Array($0) }
    #expect(quoted == testCase.wantQuoted.map(\.bytes))
    #expect(unquoted == testCase.wantUnquoted.map(\.bytes))
  }

  // The scanner keeps its machine calls on the heap, so deep
  // nesting does not overflow the stack.
  @Test func deepNesting() {
    let depth = 100_000
    func repeated(_ text: String) -> [UInt8] {
      Array(String(repeating: text, count: depth).utf8)
    }
    let tokens = scan(repeated("\"${") + repeated("}\""), .normal)
    #expect(tokens.count == 4 * depth + 1)
    #expect(tokens[4 * depth - 1].type == .closeQuote)
    #expect(tokens.last?.range.end.byte == 5 * depth)

    let heredocTokens = scan(repeated("<<EOT\n${"), .normal)
    #expect(heredocTokens.count == 2 * depth + 1)
    #expect(heredocTokens[2 * depth - 1].type == .templateInterpolation)

    let templateTokens = scan(Array("${".utf8) + repeated("\"%{"), .template)
    #expect(templateTokens.count == 2 * depth + 2)
    #expect(templateTokens[2 * depth].type == .templateControl)
  }

  // A byte order mark counts in the ranges of the tokens after it.
  @Test func byteOrderMarkAndStart() {
    let tokens = HCLSyntax.scanTokens(
      [0xEF, 0xBB, 0xBF] + Array("a = 1".utf8), filename: "f.hcl",
      start: HCLPosition(line: 3, column: 5, byte: 10), mode: .normal)
    #expect(
      tokens == [
        HCLSyntax.Token(
          type: .identifier, bytes: [0x61][...],
          range: HCLRange(
            filename: "f.hcl", start: HCLPosition(line: 3, column: 5, byte: 13),
            end: HCLPosition(line: 3, column: 6, byte: 14))),
        HCLSyntax.Token(
          type: .equal, bytes: [0x3D][...],
          range: HCLRange(
            filename: "f.hcl", start: HCLPosition(line: 3, column: 7, byte: 15),
            end: HCLPosition(line: 3, column: 8, byte: 16))),
        HCLSyntax.Token(
          type: .numberLiteral, bytes: [0x31][...],
          range: HCLRange(
            filename: "f.hcl", start: HCLPosition(line: 3, column: 9, byte: 17),
            end: HCLPosition(line: 3, column: 10, byte: 18))),
        HCLSyntax.Token(
          type: .endOfFile, bytes: [][...],
          range: HCLRange(
            filename: "f.hcl", start: HCLPosition(line: 3, column: 10, byte: 18),
            end: HCLPosition(line: 3, column: 10, byte: 18))),
      ])
  }
}
