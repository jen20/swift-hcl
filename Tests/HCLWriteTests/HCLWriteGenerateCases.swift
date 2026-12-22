// The expected results are those of Go HCL, except where a case says
// otherwise.

import Cty
import HCL
import HCLWrite

let tokensForValueCases: [ValueCase] = [
  .init(
    id: "TestTokensForValue/cty.EmptyObjectVal", val: CtyValue.emptyObject,
    want: [
      tok(.openBrace, "{", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.EmptyTupleVal", val: CtyValue.emptyTuple,
    want: [
      tok(.openBracket, "[", 0),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.False", val: CtyValue.false,
    want: [
      tok(.identifier, "false", 0)
    ]),
  .init(
    id: "TestTokensForValue/cty.ListValEmpty(cty.String)", val: CtyValue.emptyList(of: .string),
    want: [
      tok(.openBracket, "[", 0),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.MapValEmpty(cty.Bool)", val: CtyValue.emptyMap(of: .bool),
    want: [
      tok(.openBrace, "{", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.NullVal(cty.DynamicPseudoType)",
    val: CtyValue.null(.dynamic),
    want: [
      tok(.identifier, "null", 0)
    ]),
  .init(
    id: "TestTokensForValue/cty.NumberFloatVal(0.5)", val: try! CtyValue.number(parsing: "0.5"),
    want: [
      tok(.numberLiteral, "0.5", 0)
    ]),
  .init(
    id: "TestTokensForValue/cty.NumberIntVal(0)", val: CtyValue.number(0),
    want: [
      tok(.numberLiteral, "0", 0)
    ]),
  .init(
    id: "TestTokensForValue/cty.NumberIntVal(8e+13)",
    val: CtyValue.number(80_000_000_000_000 as Int64),
    want: [
      tok(.numberLiteral, "80000000000000", 0)
    ]),
  .init(
    id:
      "TestTokensForValue/cty.ObjectVal(map[string]cty.Value{\"bar\":cty.NumberIntVal(0),_\"foo\":cty.True})",
    val: CtyValue.object(["bar": CtyValue.number(0), "foo": CtyValue.true]),
    want: [
      tok(.openBrace, "{", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "bar", 2),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "0", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "foo", 2),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.ObjectVal(map[string]cty.Value{\"foo\":cty.True})",
    val: CtyValue.object(["foo": CtyValue.true]),
    want: [
      tok(.openBrace, "{", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "foo", 2),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.ObjectVal(map[string]cty.Value{\"foo_bar\":cty.True})",
    val: CtyValue.object(["foo bar": CtyValue.true]),
    want: [
      tok(.openBrace, "{", 0),
      tok(.newline, "\n", 0),
      tok(.openQuote, "\"", 2),
      tok(.quotedLiteral, "foo bar", 0),
      tok(.closeQuote, "\"", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.SetValEmpty(cty.Bool)", val: CtyValue.emptySet(of: .bool),
    want: [
      tok(.openBracket, "[", 0),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"\")", val: CtyValue.string(""),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"\\\"foo\\\"\")", val: CtyValue.string("\"foo\""),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "\\\"foo\\\"", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"foo\")", val: CtyValue.string("foo"),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "foo", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  // Differs from Go HCL, which writes a quoted string.
  .init(
    id: "TestTokensForValue/cty.StringVal(\"hello\\nworld\\n\")",
    val: CtyValue.string("hello\nworld\n"),
    want: [
      tok(.openHeredoc, "<<EOT\n", 0),
      tok(.stringLiteral, "hello\n", 0),
      tok(.stringLiteral, "world\n", 0),
      tok(.closeHeredoc, "EOT", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"hello\\r\\nworld\\r\\n\")",
    val: CtyValue.string("hello\r\nworld\r\n"),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "hello\\r\\nworld\\r\\n", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"what\\\\what\")", val: CtyValue.string("what\\what"),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "what\\\\what", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"𝄞\")", val: CtyValue.string("𝄞"),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "𝄞", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.StringVal(\"👩🏾\")", val: CtyValue.string("👩🏾"),
    want: [
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "👩🏾", 0),
      tok(.closeQuote, "\"", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.True", val: CtyValue.true,
    want: [
      tok(.identifier, "true", 0)
    ]),
  .init(
    id: "TestTokensForValue/cty.TupleVal([]cty.Value{cty.EmptyTupleVal})",
    val: CtyValue.tuple([CtyValue.emptyTuple]),
    want: [
      tok(.openBracket, "[", 0),
      tok(.openBracket, "[", 0),
      tok(.closeBracket, "]", 0),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.TupleVal([]cty.Value{cty.True,_cty.NumberIntVal(0)})",
    val: CtyValue.tuple([CtyValue.true, CtyValue.number(0)]),
    want: [
      tok(.openBracket, "[", 0),
      tok(.identifier, "true", 0),
      tok(.comma, ",", 0),
      tok(.numberLiteral, "0", 1),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForValue/cty.TupleVal([]cty.Value{cty.True})",
    val: CtyValue.tuple([CtyValue.true]),
    want: [
      tok(.openBracket, "[", 0),
      tok(.identifier, "true", 0),
      tok(.closeBracket, "]", 0),
    ]),
]

let tokensForTupleCases: [TupleCase] = [
  .init(
    id: "TestTokensForTuple/no_elements", val: [],
    want: [
      tok(.openBracket, "[", 0),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForTuple/one_element",
    val: [
      [
        tok(.openQuote, "\"", 0),
        tok(.quotedLiteral, "foo", 0),
        tok(.closeQuote, "\"", 0),
      ]
    ],
    want: [
      tok(.openBracket, "[", 0),
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "foo", 0),
      tok(.closeQuote, "\"", 0),
      tok(.closeBracket, "]", 0),
    ]),
  .init(
    id: "TestTokensForTuple/two_elements",
    val: [
      [
        tok(.identifier, "root", 0),
        tok(.dot, ".", 0),
        tok(.identifier, "attr", 0),
      ],
      [
        tok(.openQuote, "\"", 0),
        tok(.quotedLiteral, "foo", 0),
        tok(.closeQuote, "\"", 0),
      ],
    ],
    want: [
      tok(.openBracket, "[", 0),
      tok(.identifier, "root", 0),
      tok(.dot, ".", 0),
      tok(.identifier, "attr", 0),
      tok(.comma, ",", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "foo", 0),
      tok(.closeQuote, "\"", 0),
      tok(.closeBracket, "]", 0),
    ]),
]

let tokensForObjectCases: [ObjectCase] = [
  .init(
    id: "TestTokensForObject/no_attributes", val: [],
    want: [
      tok(.openBrace, "{", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForObject/one_attribute",
    val: [
      (
        name: [
          tok(.identifier, "bar", 0)
        ],
        value: [
          tok(.openQuote, "\"", 0),
          tok(.quotedLiteral, "baz", 0),
          tok(.closeQuote, "\"", 0),
        ]
      )
    ],
    want: [
      tok(.openBrace, "{", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "bar", 2),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "baz", 0),
      tok(.closeQuote, "\"", 0),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
    ]),
  .init(
    id: "TestTokensForObject/two_attributes",
    val: [
      (
        name: [
          tok(.identifier, "foo", 0)
        ],
        value: [
          tok(.identifier, "root", 0),
          tok(.dot, ".", 0),
          tok(.identifier, "attr", 0),
        ]
      ),
      (
        name: [
          tok(.identifier, "bar", 0)
        ],
        value: [
          tok(.openQuote, "\"", 0),
          tok(.quotedLiteral, "baz", 0),
          tok(.closeQuote, "\"", 0),
        ]
      ),
    ],
    want: [
      tok(.openBrace, "{", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "foo", 2),
      tok(.equal, "=", 1),
      tok(.identifier, "root", 1),
      tok(.dot, ".", 0),
      tok(.identifier, "attr", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "bar", 2),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "baz", 0),
      tok(.closeQuote, "\"", 0),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
    ]),
]

let tokensForFunctionCallCases: [FunctionCallCase] = [
  .init(
    id: "TestTokensForFunctionCall/no_arguments", funcName: "uuid", val: [],
    want: [
      tok(.identifier, "uuid", 0),
      tok(.openParen, "(", 0),
      tok(.closeParen, ")", 0),
    ]),
  .init(
    id: "TestTokensForFunctionCall/one_argument", funcName: "strlen",
    val: [
      [
        tok(.openQuote, "\"", 0),
        tok(.quotedLiteral, "hello", 0),
        tok(.closeQuote, "\"", 0),
      ]
    ],
    want: [
      tok(.identifier, "strlen", 0),
      tok(.openParen, "(", 0),
      tok(.openQuote, "\"", 0),
      tok(.quotedLiteral, "hello", 0),
      tok(.closeQuote, "\"", 0),
      tok(.closeParen, ")", 0),
    ]),
  .init(
    id: "TestTokensForFunctionCall/two_arguments", funcName: "list",
    val: [
      [
        tok(.identifier, "string", 0)
      ],
      [
        tok(.identifier, "int", 0)
      ],
    ],
    want: [
      tok(.identifier, "list", 0),
      tok(.openParen, "(", 0),
      tok(.identifier, "string", 0),
      tok(.comma, ",", 0),
      tok(.identifier, "int", 1),
      tok(.closeParen, ")", 0),
    ]),
]
