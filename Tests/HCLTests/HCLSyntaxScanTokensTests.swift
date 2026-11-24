import Testing

// Internal declarations used: HCLSyntax.scanTokens and HCLSyntax.ScanMode.
// The tests call the scanner directly, with the scan mode of each case.
@testable import HCL

private let normalCases: [ScanTokensCase] = [
  ScanTokensCase(
    "TestScanTokens_normal/#00",
    "",
    [
      tok(.endOfFile, "", 0, 1, 1, 0, 1, 1)
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/_",
    " ",
    [
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2)
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/__",
    "\n\n",
    [
      tok(.newline, "\n", 0, 1, 1, 1, 2, 1),
      tok(.newline, "\n", 1, 2, 1, 2, 3, 1),
      tok(.endOfFile, "", 2, 3, 1, 2, 3, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\\ufeff",
    "\u{FEFF}",
    [
      tok(.endOfFile, "", 3, 1, 1, 3, 1, 1)
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/_\\ufeff",
    " \u{FEFF}",
    [
      tok(.invalid, "\u{FEFF}", 1, 1, 2, 4, 1, 3),
      tok(.endOfFile, "", 4, 1, 3, 4, 1, 3),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/��",
    [0xFE, 0xFF],
    [
      tok(.badUTF8, [0xFE], 0, 1, 1, 1, 1, 2),
      tok(.badUTF8, [0xFF], 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/1",
    "1",
    [
      tok(.numberLiteral, "1", 0, 1, 1, 1, 1, 2),
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/12",
    "12",
    [
      tok(.numberLiteral, "12", 0, 1, 1, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/12.3",
    "12.3",
    [
      tok(.numberLiteral, "12.3", 0, 1, 1, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/1e2",
    "1e2",
    [
      tok(.numberLiteral, "1e2", 0, 1, 1, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/1e+2",
    "1e+2",
    [
      tok(.numberLiteral, "1e+2", 0, 1, 1, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/hello",
    "hello",
    [
      tok(.identifier, "hello", 0, 1, 1, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/_ello",
    "_ello",
    [
      tok(.identifier, "_ello", 0, 1, 1, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/hel_o",
    "hel_o",
    [
      tok(.identifier, "hel_o", 0, 1, 1, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/hel-o",
    "hel-o",
    [
      tok(.identifier, "hel-o", 0, 1, 1, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/h3ll0",
    "h3ll0",
    [
      tok(.identifier, "h3ll0", 0, 1, 1, 5, 1, 6),
      tok(.endOfFile, "", 5, 1, 6, 5, 1, 6),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/he\u{301}llo",
    "he\u{301}llo",
    [
      tok(.identifier, "he\u{301}llo", 0, 1, 1, 7, 1, 6),
      tok(.endOfFile, "", 7, 1, 6, 7, 1, 6),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/::",
    "::",
    [
      tok(.doubleColon, "::", 0, 1, 1, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/a::b",
    "a::b",
    [
      tok(.identifier, "a", 0, 1, 1, 1, 1, 2),
      tok(.doubleColon, "::", 1, 1, 2, 3, 1, 4),
      tok(.identifier, "b", 3, 1, 4, 4, 1, 5),
      tok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"\"",
    "\"\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.closeQuote, "\"", 1, 1, 2, 2, 1, 3),
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello\"",
    "\"hello\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello", 1, 1, 2, 6, 1, 7),
      tok(.closeQuote, "\"", 6, 1, 7, 7, 1, 8),
      tok(.endOfFile, "", 7, 1, 8, 7, 1, 8),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello,_\\\"world\\\"!\"",
    "\"hello, \\\"world\\\"!\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello, \\\"world\\\"!", 1, 1, 2, 18, 1, 19),
      tok(.closeQuote, "\"", 18, 1, 19, 19, 1, 20),
      tok(.endOfFile, "", 19, 1, 20, 19, 1, 20),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_$$\"",
    "\"hello $$\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "$", 7, 1, 8, 8, 1, 9),
      tok(.quotedLiteral, "$", 8, 1, 9, 9, 1, 10),
      tok(.closeQuote, "\"", 9, 1, 10, 10, 1, 11),
      tok(.endOfFile, "", 10, 1, 11, 10, 1, 11),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_%%\"",
    "\"hello %%\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "%", 7, 1, 8, 8, 1, 9),
      tok(.quotedLiteral, "%", 8, 1, 9, 9, 1, 10),
      tok(.closeQuote, "\"", 9, 1, 10, 10, 1, 11),
      tok(.endOfFile, "", 10, 1, 11, 10, 1, 11),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_$\"",
    "\"hello $\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "$", 7, 1, 8, 8, 1, 9),
      tok(.closeQuote, "\"", 8, 1, 9, 9, 1, 10),
      tok(.endOfFile, "", 9, 1, 10, 9, 1, 10),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_%\"",
    "\"hello %\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "%", 7, 1, 8, 8, 1, 9),
      tok(.closeQuote, "\"", 8, 1, 9, 9, 1, 10),
      tok(.endOfFile, "", 9, 1, 10, 9, 1, 10),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_$${world}\"",
    "\"hello $${world}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "$${", 7, 1, 8, 10, 1, 11),
      tok(.quotedLiteral, "world}", 10, 1, 11, 16, 1, 17),
      tok(.closeQuote, "\"", 16, 1, 17, 17, 1, 18),
      tok(.endOfFile, "", 17, 1, 18, 17, 1, 18),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_%%{world}\"",
    "\"hello %%{world}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "%%{", 7, 1, 8, 10, 1, 11),
      tok(.quotedLiteral, "world}", 10, 1, 11, 16, 1, 17),
      tok(.closeQuote, "\"", 16, 1, 17, 17, 1, 18),
      tok(.endOfFile, "", 17, 1, 18, 17, 1, 18),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"hello_%${world}\"",
    "\"hello %${world}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.quotedLiteral, "hello ", 1, 1, 2, 7, 1, 8),
      tok(.quotedLiteral, "%", 7, 1, 8, 8, 1, 9),
      tok(.templateInterpolation, "${", 8, 1, 9, 10, 1, 11),
      tok(.identifier, "world", 10, 1, 11, 15, 1, 16),
      tok(.templateSequenceEnd, "}", 15, 1, 16, 16, 1, 17),
      tok(.closeQuote, "\"", 16, 1, 17, 17, 1, 18),
      tok(.endOfFile, "", 17, 1, 18, 17, 1, 18),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"${1}\"",
    "\"${1}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.numberLiteral, "1", 3, 1, 4, 4, 1, 5),
      tok(.templateSequenceEnd, "}", 4, 1, 5, 5, 1, 6),
      tok(.closeQuote, "\"", 5, 1, 6, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"%{a}\"",
    "\"%{a}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateControl, "%{", 1, 1, 2, 3, 1, 4),
      tok(.identifier, "a", 3, 1, 4, 4, 1, 5),
      tok(.templateSequenceEnd, "}", 4, 1, 5, 5, 1, 6),
      tok(.closeQuote, "\"", 5, 1, 6, 6, 1, 7),
      tok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"${{}}\"",
    "\"${{}}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.openBrace, "{", 3, 1, 4, 4, 1, 5),
      tok(.closeBrace, "}", 4, 1, 5, 5, 1, 6),
      tok(.templateSequenceEnd, "}", 5, 1, 6, 6, 1, 7),
      tok(.closeQuote, "\"", 6, 1, 7, 7, 1, 8),
      tok(.endOfFile, "", 7, 1, 8, 7, 1, 8),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"${\"\"}\"",
    "\"${\"\"}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.openQuote, "\"", 3, 1, 4, 4, 1, 5),
      tok(.closeQuote, "\"", 4, 1, 5, 5, 1, 6),
      tok(.templateSequenceEnd, "}", 5, 1, 6, 6, 1, 7),
      tok(.closeQuote, "\"", 6, 1, 7, 7, 1, 8),
      tok(.endOfFile, "", 7, 1, 8, 7, 1, 8),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/\"${\"${a}\"}\"",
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
    "TestScanTokens_normal/\"${\"${a}_foo\"}\"",
    "\"${\"${a} foo\"}\"",
    [
      tok(.openQuote, "\"", 0, 1, 1, 1, 1, 2),
      tok(.templateInterpolation, "${", 1, 1, 2, 3, 1, 4),
      tok(.openQuote, "\"", 3, 1, 4, 4, 1, 5),
      tok(.templateInterpolation, "${", 4, 1, 5, 6, 1, 7),
      tok(.identifier, "a", 6, 1, 7, 7, 1, 8),
      tok(.templateSequenceEnd, "}", 7, 1, 8, 8, 1, 9),
      tok(.quotedLiteral, " foo", 8, 1, 9, 12, 1, 13),
      tok(.closeQuote, "\"", 12, 1, 13, 13, 1, 14),
      tok(.templateSequenceEnd, "}", 13, 1, 14, 14, 1, 15),
      tok(.closeQuote, "\"", 14, 1, 15, 15, 1, 16),
      tok(.endOfFile, "", 15, 1, 16, 15, 1, 16),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOT_hello_world_EOT_",
    "<<EOT\nhello world\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "hello world\n", 6, 2, 1, 18, 3, 1),
      tok(.closeHeredoc, "EOT", 18, 3, 1, 21, 3, 4),
      tok(.newline, "\n", 21, 3, 4, 22, 4, 1),
      tok(.endOfFile, "", 22, 4, 1, 22, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOT__hello_world__EOT__",
    "<<EOT\r\nhello world\r\nEOT\r\n",
    [
      tok(.openHeredoc, "<<EOT\r\n", 0, 1, 1, 7, 2, 1),
      tok(.stringLiteral, "hello world\r\n", 7, 2, 1, 20, 3, 1),
      tok(.closeHeredoc, "EOT", 20, 3, 1, 23, 3, 4),
      tok(.newline, "\r\n", 23, 3, 4, 25, 4, 1),
      tok(.endOfFile, "", 25, 4, 1, 25, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOT_hello_${name}_EOT_",
    "<<EOT\nhello ${name}\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "hello ", 6, 2, 1, 12, 2, 7),
      tok(.templateInterpolation, "${", 12, 2, 7, 14, 2, 9),
      tok(.identifier, "name", 14, 2, 9, 18, 2, 13),
      tok(.templateSequenceEnd, "}", 18, 2, 13, 19, 2, 14),
      tok(.stringLiteral, "\n", 19, 2, 14, 20, 3, 1),
      tok(.closeHeredoc, "EOT", 20, 3, 1, 23, 3, 4),
      tok(.newline, "\n", 23, 3, 4, 24, 4, 1),
      tok(.endOfFile, "", 24, 4, 1, 24, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOT_${name}EOT_EOT_",
    "<<EOT\n${name}EOT\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.templateInterpolation, "${", 6, 2, 1, 8, 2, 3),
      tok(.identifier, "name", 8, 2, 3, 12, 2, 7),
      tok(.templateSequenceEnd, "}", 12, 2, 7, 13, 2, 8),
      tok(.stringLiteral, "EOT\n", 13, 2, 8, 17, 3, 1),
      tok(.closeHeredoc, "EOT", 17, 3, 1, 20, 3, 4),
      tok(.newline, "\n", 20, 3, 4, 21, 4, 1),
      tok(.endOfFile, "", 21, 4, 1, 21, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOT___hello_world_EOT_",
    "<<EOT\n  hello world\nEOT\n",
    [
      tok(.openHeredoc, "<<EOT\n", 0, 1, 1, 6, 2, 1),
      tok(.stringLiteral, "  hello world\n", 6, 2, 1, 20, 3, 1),
      tok(.closeHeredoc, "EOT", 20, 3, 1, 23, 3, 4),
      tok(.newline, "\n", 23, 3, 4, 24, 4, 1),
      tok(.endOfFile, "", 24, 4, 1, 24, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<-EOT___hello_world_EOT_",
    "<<-EOT\n  hello world\nEOT\n",
    [
      tok(.openHeredoc, "<<-EOT\n", 0, 1, 1, 7, 2, 1),
      tok(.stringLiteral, "  hello world\n", 7, 2, 1, 21, 3, 1),
      tok(.closeHeredoc, "EOT", 21, 3, 1, 24, 3, 4),
      tok(.newline, "\n", 24, 3, 4, 25, 4, 1),
      tok(.endOfFile, "", 25, 4, 1, 25, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<-EOT___hello_world__EOT_",
    "<<-EOT\n  hello world\n EOT\n",
    [
      tok(.openHeredoc, "<<-EOT\n", 0, 1, 1, 7, 2, 1),
      tok(.stringLiteral, "  hello world\n", 7, 2, 1, 21, 3, 1),
      tok(.closeHeredoc, " EOT", 21, 3, 1, 25, 3, 5),
      tok(.newline, "\n", 25, 3, 5, 26, 4, 1),
      tok(.endOfFile, "", 26, 4, 1, 26, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOF_${<<-EOF_hello_EOF_}_EOF_",
    "<<EOF\n${<<-EOF\nhello\nEOF\n}\nEOF\n",
    [
      tok(.openHeredoc, "<<EOF\n", 0, 1, 1, 6, 2, 1),
      tok(.templateInterpolation, "${", 6, 2, 1, 8, 2, 3),
      tok(.openHeredoc, "<<-EOF\n", 8, 2, 3, 15, 3, 1),
      tok(.stringLiteral, "hello\n", 15, 3, 1, 21, 4, 1),
      tok(.closeHeredoc, "EOF", 21, 4, 1, 24, 4, 4),
      tok(.newline, "\n", 24, 4, 4, 25, 5, 1),
      tok(.templateSequenceEnd, "}", 25, 5, 1, 26, 5, 2),
      tok(.stringLiteral, "\n", 26, 5, 2, 27, 6, 1),
      tok(.closeHeredoc, "EOF", 27, 6, 1, 30, 6, 4),
      tok(.newline, "\n", 30, 6, 4, 31, 7, 1),
      tok(.endOfFile, "", 31, 7, 1, 31, 7, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOF__hello_EOF_",
    "<<EOF \nhello\nEOF\n",
    [
      tok(.lessThan, "<", 0, 1, 1, 1, 1, 2),
      tok(.lessThan, "<", 1, 1, 2, 2, 1, 3),
      tok(.identifier, "EOF", 2, 1, 3, 5, 1, 6),
      tok(.newline, "\n", 6, 1, 7, 7, 2, 1),
      tok(.identifier, "hello", 7, 2, 1, 12, 2, 6),
      tok(.newline, "\n", 12, 2, 6, 13, 3, 1),
      tok(.identifier, "EOF", 13, 3, 1, 16, 3, 4),
      tok(.newline, "\n", 16, 3, 4, 17, 4, 1),
      tok(.endOfFile, "", 17, 4, 1, 17, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/<<EOF__hello_EOF__",
    "<<EOF \nhello\nEOF \n",
    [
      tok(.lessThan, "<", 0, 1, 1, 1, 1, 2),
      tok(.lessThan, "<", 1, 1, 2, 2, 1, 3),
      tok(.identifier, "EOF", 2, 1, 3, 5, 1, 6),
      tok(.newline, "\n", 6, 1, 7, 7, 2, 1),
      tok(.identifier, "hello", 7, 2, 1, 12, 2, 6),
      tok(.newline, "\n", 12, 2, 6, 13, 3, 1),
      tok(.identifier, "EOF", 13, 3, 1, 16, 3, 4),
      tok(.newline, "\n", 17, 3, 5, 18, 4, 1),
      tok(.endOfFile, "", 18, 4, 1, 18, 4, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/_(1_+_2)_*_3_",
    " (1 + 2) * 3 ",
    [
      tok(.openParen, "(", 1, 1, 2, 2, 1, 3),
      tok(.numberLiteral, "1", 2, 1, 3, 3, 1, 4),
      tok(.plus, "+", 4, 1, 5, 5, 1, 6),
      tok(.numberLiteral, "2", 6, 1, 7, 7, 1, 8),
      tok(.closeParen, ")", 7, 1, 8, 8, 1, 9),
      tok(.star, "*", 9, 1, 10, 10, 1, 11),
      tok(.numberLiteral, "3", 11, 1, 12, 12, 1, 13),
      tok(.endOfFile, "", 13, 1, 14, 13, 1, 14),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/9%8",
    "9%8",
    [
      tok(.numberLiteral, "9", 0, 1, 1, 1, 1, 2),
      tok(.percent, "%", 1, 1, 2, 2, 1, 3),
      tok(.numberLiteral, "8", 2, 1, 3, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/_a_=_1_",
    "\na = 1\n",
    [
      tok(.newline, "\n", 0, 1, 1, 1, 2, 1),
      tok(.identifier, "a", 1, 2, 1, 2, 2, 2),
      tok(.equal, "=", 3, 2, 3, 4, 2, 4),
      tok(.numberLiteral, "1", 5, 2, 5, 6, 2, 6),
      tok(.newline, "\n", 6, 2, 6, 7, 3, 1),
      tok(.endOfFile, "", 7, 3, 1, 7, 3, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/#_hello_",
    "# hello\n",
    [
      tok(.comment, "# hello\n", 0, 1, 1, 8, 2, 1),
      tok(.endOfFile, "", 8, 2, 1, 8, 2, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal///_hello_",
    "// hello\n",
    [
      tok(.comment, "// hello\n", 0, 1, 1, 9, 2, 1),
      tok(.endOfFile, "", 9, 2, 1, 9, 2, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal///_hello_//_hello",
    "// hello\n// hello",
    [
      tok(.comment, "// hello\n", 0, 1, 1, 9, 2, 1),
      tok(.comment, "// hello", 9, 2, 1, 17, 2, 9),
      tok(.endOfFile, "", 17, 2, 9, 17, 2, 9),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal///_hello_foo_//_hello",
    "// hello\nfoo\n// hello",
    [
      tok(.comment, "// hello\n", 0, 1, 1, 9, 2, 1),
      tok(.identifier, "foo", 9, 2, 1, 12, 2, 4),
      tok(.newline, "\n", 12, 2, 4, 13, 3, 1),
      tok(.comment, "// hello", 13, 3, 1, 21, 3, 9),
      tok(.endOfFile, "", 21, 3, 9, 21, 3, 9),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/#_hello_#_hello",
    "# hello\n# hello",
    [
      tok(.comment, "# hello\n", 0, 1, 1, 8, 2, 1),
      tok(.comment, "# hello", 8, 2, 1, 15, 2, 8),
      tok(.endOfFile, "", 15, 2, 8, 15, 2, 8),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/#_hello_foo_#_hello",
    "# hello\nfoo\n# hello",
    [
      tok(.comment, "# hello\n", 0, 1, 1, 8, 2, 1),
      tok(.identifier, "foo", 8, 2, 1, 11, 2, 4),
      tok(.newline, "\n", 11, 2, 4, 12, 3, 1),
      tok(.comment, "# hello", 12, 3, 1, 19, 3, 8),
      tok(.endOfFile, "", 19, 3, 8, 19, 3, 8),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal//*_hello_*/",
    "/* hello */",
    [
      tok(.comment, "/* hello */", 0, 1, 1, 11, 1, 12),
      tok(.endOfFile, "", 11, 1, 12, 11, 1, 12),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal//*_hello_*/_howdy_/*_hey_*/",
    "/* hello */ howdy /* hey */",
    [
      tok(.comment, "/* hello */", 0, 1, 1, 11, 1, 12),
      tok(.identifier, "howdy", 12, 1, 13, 17, 1, 18),
      tok(.comment, "/* hey */", 18, 1, 19, 27, 1, 28),
      tok(.endOfFile, "", 27, 1, 28, 27, 1, 28),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/🌻",
    "🌻",
    [
      tok(.invalid, "🌻", 0, 1, 1, 4, 1, 2),
      tok(.endOfFile, "", 4, 1, 2, 4, 1, 2),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/|",
    "|",
    [
      tok(.bitwiseOr, "|", 0, 1, 1, 1, 1, 2),
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/�",
    [0x80],
    [
      tok(.badUTF8, [0x80], 0, 1, 1, 1, 1, 2),
      tok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/_��",
    [0x20, 0x80, 0x80],
    [
      tok(.badUTF8, [0x80], 1, 1, 2, 2, 1, 3),
      tok(.badUTF8, [0x80], 2, 1, 3, 3, 1, 4),
      tok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/__#01",
    "\t\t",
    [
      tok(.endOfFile, "", 2, 1, 3, 2, 1, 3)
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_normal/locals_{___is_percent_=_percent_sign_==_\"%\"_?_true_:_false_}_",
    "locals {\n  is_percent = percent_sign == \"%\" ? true : false\n}\n",
    [
      tok(.identifier, "locals", 0, 1, 1, 6, 1, 7),
      tok(.openBrace, "{", 7, 1, 8, 8, 1, 9),
      tok(.newline, "\n", 8, 1, 9, 9, 2, 1),
      tok(.identifier, "is_percent", 11, 2, 3, 21, 2, 13),
      tok(.equal, "=", 22, 2, 14, 23, 2, 15),
      tok(.identifier, "percent_sign", 24, 2, 16, 36, 2, 28),
      tok(.doubleEqual, "==", 37, 2, 29, 39, 2, 31),
      tok(.openQuote, "\"", 40, 2, 32, 41, 2, 33),
      tok(.quotedLiteral, "%", 41, 2, 33, 42, 2, 34),
      tok(.closeQuote, "\"", 42, 2, 34, 43, 2, 35),
      tok(.question, "?", 44, 2, 36, 45, 2, 37),
      tok(.identifier, "true", 46, 2, 38, 50, 2, 42),
      tok(.colon, ":", 51, 2, 43, 52, 2, 44),
      tok(.identifier, "false", 53, 2, 45, 58, 2, 50),
      tok(.newline, "\n", 58, 2, 50, 59, 3, 1),
      tok(.closeBrace, "}", 59, 3, 1, 60, 3, 2),
      tok(.newline, "\n", 60, 3, 2, 61, 4, 1),
      tok(.endOfFile, "", 61, 4, 1, 61, 4, 1),
    ]
  ),
]

private let templateCases: [ScanTokensCase] = [
  ScanTokensCase(
    "TestScanTokens_template/#00",
    "",
    [
      tok(.endOfFile, "", 0, 1, 1, 0, 1, 1)
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_template/_hello_",
    " hello ",
    [
      tok(.stringLiteral, " hello ", 0, 1, 1, 7, 1, 8),
      tok(.endOfFile, "", 7, 1, 8, 7, 1, 8),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_template/_hello_#01",
    "\nhello\n",
    [
      tok(.stringLiteral, "\n", 0, 1, 1, 1, 2, 1),
      tok(.stringLiteral, "hello\n", 1, 2, 1, 7, 3, 1),
      tok(.endOfFile, "", 7, 3, 1, 7, 3, 1),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_template/hello_${foo}_hello",
    "hello ${foo} hello",
    [
      tok(.stringLiteral, "hello ", 0, 1, 1, 6, 1, 7),
      tok(.templateInterpolation, "${", 6, 1, 7, 8, 1, 9),
      tok(.identifier, "foo", 8, 1, 9, 11, 1, 12),
      tok(.templateSequenceEnd, "}", 11, 1, 12, 12, 1, 13),
      tok(.stringLiteral, " hello", 12, 1, 13, 18, 1, 19),
      tok(.endOfFile, "", 18, 1, 19, 18, 1, 19),
    ]
  ),
  ScanTokensCase(
    "TestScanTokens_template/hello_${~foo~}_hello",
    "hello ${~foo~} hello",
    [
      tok(.stringLiteral, "hello ", 0, 1, 1, 6, 1, 7),
      tok(.templateInterpolation, "${~", 6, 1, 7, 9, 1, 10),
      tok(.identifier, "foo", 9, 1, 10, 12, 1, 13),
      tok(.templateSequenceEnd, "~}", 12, 1, 13, 14, 1, 15),
      tok(.stringLiteral, " hello", 14, 1, 15, 20, 1, 21),
      tok(.endOfFile, "", 20, 1, 21, 20, 1, 21),
    ]
  ),
]

private func scan(_ input: TestBytes, _ mode: HCLSyntax.ScanMode) -> [HCLSyntax.Token] {
  HCLSyntax.scanTokens(input.bytes, filename: "", start: .initial, mode: mode)
}

@Suite struct HCLSyntaxScanTokensTests {
  @Test("TestScanTokens_normal", arguments: normalCases)
  func normal(_ testCase: ScanTokensCase) {
    #expect(scan(testCase.input, .normal) == testCase.want)
  }

  @Test("TestScanTokens_template", arguments: templateCases)
  func template(_ testCase: ScanTokensCase) {
    #expect(scan(testCase.input, .template) == testCase.want)
  }
}
