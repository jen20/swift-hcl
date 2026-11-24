// The expected results are those of Go HCL.

import Cty
import HCL
import HCLWrite

let setItemEscapedKeyCases: [EscapedKeyCase] = [
  .init(id: "for keyword", key: "for", wantKey: "\"for\""),
  .init(id: "TestObjectConsExprSetItem_escapedKey/backslash", key: "a\\b", wantKey: "\"a\\\\b\""),
  .init(
    id: "TestObjectConsExprSetItem_escapedKey/directive", key: "%{hat}", wantKey: "\"%%{hat}\""),
  .init(
    id: "TestObjectConsExprSetItem_escapedKey/double_quote", key: "say \"hi\"",
    wantKey: "\"say \\\"hi\\\"\""),
  .init(id: "TestObjectConsExprSetItem_escapedKey/empty", key: "", wantKey: "\"\""),
  .init(
    id: "TestObjectConsExprSetItem_escapedKey/interpolation", key: "${hat}", wantKey: "\"$${hat}\""),
]

let setItemRawCases: [SetItemRawCase] = [
  .init(
    id:
      "TestObjectConsExprSetItemRaw/a_=__\"bowler\"_in_a_=_{_____hat_=_\"derby\",_(cat)_=_\"calico\"_}_",
    src: "a = {\n\t\t\t\that = \"derby\", (cat) = \"calico\" }\n", attrName: "a", key: "hat",
    tokens: [
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "bowler", 0),
      tok(.closeQuote, "\"", 0),
    ],
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "hat", 0),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "bowler", 0),
      tok(.closeQuote, "\"", 0),
      tok(.comma, ",", 0),
      tok(.openParen, "(", 1),
      tok(.identifier, "cat", 0),
      tok(.closeParen, ")", 0),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "calico", 0),
      tok(.closeQuote, "\"", 0),
      tok(.closeBrace, "}", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id:
      "TestObjectConsExprSetItemRaw/a_=__\"fruit_bat\"_in_a_=_{_____hat_=_\"derby\",_(cat)_=_\"calico\"_}_",
    src: "a = {\n\t\t\t\that = \"derby\", (cat) = \"calico\" }\n", attrName: "a", key: "bat",
    tokens: [
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "fruit bat", 0),
      tok(.closeQuote, "\"", 0),
    ],
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "hat", 2),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "derby", 0),
      tok(.closeQuote, "\"", 0),
      tok(.comma, ",", 0),
      tok(.openParen, "(", 1),
      tok(.identifier, "cat", 0),
      tok(.closeParen, ")", 0),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "calico", 0),
      tok(.closeQuote, "\"", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "bat", 2),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "fruit bat", 0),
      tok(.closeQuote, "\"", 0),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let setItemValueCases: [SetItemValueCase] = [
  .init(
    id:
      "TestObjectConsExprSetItemValue/a_=_bowler_in_a_=_{_____hat_=_\"derby\",_(cat)_=_\"calico\"_}_",
    src: "a = {\n\t\t\t\that = \"derby\", (cat) = \"calico\" }\n", attrName: "a", key: "hat",
    ctyValue: CtyValue.string("bowler"),
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "hat", 0),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "bowler", 0),
      tok(.closeQuote, "\"", 0),
      tok(.comma, ",", 0),
      tok(.openParen, "(", 1),
      tok(.identifier, "cat", 0),
      tok(.closeParen, ")", 0),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "calico", 0),
      tok(.closeQuote, "\"", 0),
      tok(.closeBrace, "}", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ])
]

let setItemTraversalCases: [SetItemTraversalCase] = [
  .init(
    id:
      "TestObjectConsExprSetItemTraversal/a_=_var.fancy_hat_in_a_=_{_____hat_=_\"derby\",_(cat)_=_\"calico\"_}_",
    src: "a = {\n\t\t\t\that = \"derby\", (cat) = \"calico\" }\n", attrName: "a", key: "hat",
    traversal: HCLTraversal("var.fancy_hat"),
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "hat", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "var.fancy_hat", 1),
      tok(.comma, ",", 0),
      tok(.openParen, "(", 1),
      tok(.identifier, "cat", 0),
      tok(.closeParen, ")", 0),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "calico", 0),
      tok(.closeQuote, "\"", 0),
      tok(.closeBrace, "}", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ])
]

let setItemQuotedKeyCases: [SourceCase] = [
  .init(
    id: "TestObjectConsExprSetItem_quotedKey/multi-line",
    src: "a = {\n  \"hat\" = \"derby\"\n  cat = \"calico\"\n}\n",
    want: "a = {\n  \"hat\" = \"bowler\"\n  cat   = \"calico\"\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_quotedKey/single-line", src: "a = { \"hat\" = \"derby\" }\n",
    want: "a = { \"hat\" = \"bowler\" }\n"),
]

let setItemLayoutCases: [LayoutCase] = [
  .init(
    id: "TestObjectConsExprSetItem_layout/comment_before_closing_brace",
    src: "\na = {\n  hat = \"derby\"\n\n  # end of a\n}\n", set: ["dog", "cat"],
    want: "\na = {\n  hat = \"derby\"\n  dog = \"bowler\"\n  cat = \"bowler\"\n\n  # end of a\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/comment_in_empty_multi-line_object",
    src: "\na = {\n  # nothing yet\n}\n", set: ["dog"],
    want: "\na = {\n  dog = \"bowler\"\n  # nothing yet\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/empty_object", src: "\na = {}\n", set: ["dog"],
    want: "\na = { dog = \"bowler\" }\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/empty_object,_two_new_items", src: "\na = {}\n",
    set: ["dog", "cat"], want: "\na = { dog = \"bowler\", cat = \"bowler\" }\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/inline_comment_before_closing_brace",
    src: "\na = {\n  hat = \"derby\"\n/* end of a */ }\n", set: ["dog"],
    want: "\na = {\n  hat = \"derby\"\n  dog = \"bowler\"\n/* end of a */ }\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/line_comment_after_last_item",
    src: "\na = {\n  hat = \"derby\", # a hat\n  # end of a\n}\n", set: ["dog"],
    want: "\na = {\n  hat = \"derby\", # a hat\n  dog = \"bowler\"\n  # end of a\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/multi-line_object",
    src: "\na = {\n  hat = \"derby\"\n}\n", set: ["dog"],
    want: "\na = {\n  hat = \"derby\"\n  dog = \"bowler\"\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/multi-line_object_with_brace_after_last_item",
    src: "\na = {\n  hat = \"derby\" }\n", set: ["dog"],
    want: "\na = {\n  hat = \"derby\"\n  dog = \"bowler\"\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/multi-line_object_with_items_sharing_a_line",
    src: "\na = {\n  hat = \"derby\", cat = \"calico\"\n}\n", set: ["dog"],
    want: "\na = {\n  hat = \"derby\", cat = \"calico\"\n  dog = \"bowler\"\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/multi-line_object_with_trailing_comma",
    src: "\na = {\n  hat = \"derby\",\n}\n", set: ["dog"],
    want: "\na = {\n  hat = \"derby\",\n  dog = \"bowler\"\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/nested_object",
    src: "\na = {\n  hat = {\n    style = \"derby\"\n  }\n}\n", set: ["dog"],
    want: "\na = {\n  hat = {\n    style = \"derby\"\n  }\n  dog = \"bowler\"\n}\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/single-line_object", src: "\na = { hat = \"derby\" }\n",
    set: ["dog"], want: "\na = { hat = \"derby\", dog = \"bowler\" }\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/single-line_object,_two_new_items",
    src: "\na = { hat = \"derby\" }\n", set: ["dog", "cat"],
    want: "\na = { hat = \"derby\", dog = \"bowler\", cat = \"bowler\" }\n"),
  .init(
    id: "TestObjectConsExprSetItem_layout/single-line_object_with_trailing_comma",
    src: "\na = { hat = \"derby\", }\n", set: ["dog"],
    want: "\na = { hat = \"derby\", dog = \"bowler\" }\n"),
]
