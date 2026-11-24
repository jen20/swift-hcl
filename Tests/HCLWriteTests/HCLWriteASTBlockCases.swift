// The expected results are those of Go HCL.

import Cty
import HCL
import HCLWrite

let setTypeBuildTokensCases: [SetTypeCase] = [
  .init(
    id: "TestBlockSetType_buildTokens/foo_bar_[]_in_foo_{}", src: "foo {}", oldTypeName: "foo",
    newTypeName: "bar", labels: [],
    want: [
      tok(.identifier, "bar", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ])
]

let setLabelsCases: [SetLabelsCase] = [
  .init(
    id: "TestBlockSetLabels/foo_[]_[fuga]_in_foo_{}", src: "foo {}", typeName: "foo", oldLabels: [],
    newLabels: ["fuga"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "fuga", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBlockSetLabels/foo_[hoge]_[]_in_foo_\"hoge\"_{}", src: "foo \"hoge\" {}",
    typeName: "foo", oldLabels: ["hoge"], newLabels: [],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBlockSetLabels/foo_[hoge]_[fuga]_in_foo_\"hoge\"_{}", src: "foo \"hoge\" {}",
    typeName: "foo", oldLabels: ["hoge"], newLabels: ["fuga"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "fuga", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBlockSetLabels/foo_[hoge_]_[fuga]_in_foo_\"hoge\"_/*_foo_*/__\"\"_{}",
    src: "foo \"hoge\" /* foo */  \"\" {}", typeName: "foo", oldLabels: ["hoge", ""],
    newLabels: ["fuga"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "fuga", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBlockSetLabels/foo_[hoge_fuga]_[hoge_piyo]_in_foo_\"hoge\"_\"fuga\"_{}",
    src: "foo \"hoge\" \"fuga\" {}", typeName: "foo", oldLabels: ["hoge", "fuga"],
    newLabels: ["hoge", "piyo"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "hoge", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "piyo", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBlockSetLabels/foo_[hoge_piyo]_[fuga]_in_foo_\"hoge\"_/*_fuga_*/_\"piyo\"_{}",
    src: "foo \"hoge\" /* fuga */ \"piyo\" {}", typeName: "foo", oldLabels: ["hoge", "piyo"],
    newLabels: ["fuga"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "fuga", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
]
