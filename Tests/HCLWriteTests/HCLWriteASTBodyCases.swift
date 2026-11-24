// The expected results are those of Go HCL.

import Cty
import HCL
import HCLWrite

let setAttributeValueCases: [SetAttributeValueCase] = [
  .init(
    id: "TestBodySetAttributeValue/a_=_cty.True_in_", src: "", name: "a", val: CtyValue.true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeValue/a_=_cty.True_in_a_=_1_b_=_false_", src: "a = 1\nb = false\n",
    name: "a", val: CtyValue.true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeValue/a_=_cty.True_in_a_=_false_", src: "a = false\n", name: "a",
    val: CtyValue.true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeValue/a_=_cty.True_in_b_=_false_", src: "b = false\n", name: "a",
    val: CtyValue.true,
    want: [
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let setAttributeTraversalCases: [SetAttributeTraversalCase] = [
  .init(
    id: "TestBodySetAttributeTraversal/a_=_b.c.d_in_", src: "", name: "a", trav: "b.c.d",
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "b", 1),
      tok(.dot, ".", 0),
      tok(.identifier, "c", 0),
      tok(.dot, ".", 0),
      tok(.identifier, "d", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeTraversal/a_=_b[0].c_in_", src: "", name: "a", trav: "b[0].c",
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "b", 1),
      tok(.openBracket, "[", 0),
      tok(.numberLiteral, "0", 0),
      tok(.closeBracket, "]", 0),
      tok(.dot, ".", 0),
      tok(.identifier, "c", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeTraversal/a_=_b[0]_in_", src: "", name: "a", trav: "b[0]",
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "b", 1),
      tok(.openBracket, "[", 0),
      tok(.numberLiteral, "0", 0),
      tok(.closeBracket, "]", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeTraversal/a_=_b_in_", src: "", name: "a", trav: "b",
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "b", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let setAttributeTraversalReturnsCases: [ConfigCase] = [
  .init(
    id:
      "TestBodySetAttributeTraversal_ReturnsTheAttribute/attribute_`one`_is_already_set_to_a_value",
    config: "one = 1", want: "one =the.loneliest.number"),
  .init(
    id: "TestBodySetAttributeTraversal_ReturnsTheAttribute/attribute_`one`_is_not_set_to_a_value",
    config: "two = 2", want: "one=the.loneliest.number\n"),
]

let setAttributeRawCases: [SetAttributeRawCase] = [
  .init(
    id: "TestBodySetAttributeRaw/a_=_true_in_", src: "", name: "a",
    tokens: [
      tok(.identifier, "true", 0)
    ],
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeRaw/a_=_true_in_a_=_23_", src: "a = 23\n", name: "a",
    tokens: [
      tok(.identifier, "true", 0)
    ],
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodySetAttributeRaw/a_=_true_in_b_=_23_", src: "b = 23\n", name: "a",
    tokens: [
      tok(.identifier, "true", 0)
    ],
    want: [
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "23", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "true", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let setAttributeRawReturnsCases: [ConfigCase] = [
  .init(
    id: "TestBodySetAttributeRaw_ReturnsTheAttribute/attribute_`one`_is_already_set_to_a_value",
    config: "one = 1", want: "one =\"the loneliest number\""),
  .init(
    id: "TestBodySetAttributeRaw_ReturnsTheAttribute/attribute_`one`_is_not_set_to_a_value",
    config: "two = 2", want: "one=\"the loneliest number\"\n"),
]

let setAttributeValueReturnsCases: [ConfigCase] = [
  .init(
    id: "TestBodySetAttributeValue_ReturnsTheAttribute/attribute_`one`_is_already_set_to_a_value",
    config: "one = 1", want: "one =\"the loneliest number\""),
  .init(
    id: "TestBodySetAttributeValue_ReturnsTheAttribute/attribute_`one`_is_not_set_to_a_value",
    config: "two = 2", want: "one=\"the loneliest number\"\n"),
]

let setAttributeValueInBlockCases: [SetAttributeValueInBlockCase] = [
  .init(
    id: "TestBodySetAttributeValueInBlock/attr1_=_cty.StringVal(\"updated1\")_in_service_label1",
    src: "service \"label1\" {\n  attr1 = \"val1\"\n}\n", typeName: "service", labels: ["label1"],
    attr: "attr1", val: CtyValue.string("updated1"),
    want: "service \"label1\" {\n  attr1 = \"updated1\"\n}\n")
]

let setAttributeValueInNestedBlockCases: [SetAttributeValueInNestedBlockCase] = [
  .init(
    id:
      "TestBodySetAttributeValueInNestedBlock/attr2_=_cty.StringVal(\"updated2\")_in_child_in_parent",
    src: "parent {\n  attr1 = \"val1\"\n  child {\n    attr2 = \"val2\"\n  }\n}\n",
    parentTypeName: "parent", childTypeName: "child", attr: "attr2",
    val: CtyValue.string("updated2"),
    want: "parent {\n  attr1 = \"val1\"\n  child {\n    attr2 = \"updated2\"\n  }\n}\n")
]

let removeAttributeCases: [RemoveAttributeCase] = [
  .init(
    id: "TestBodyRemoveAttribute/a_in_", src: "", name: "a",
    want: [
      tok(.endOfFile, "", 0)
    ]),
  .init(
    id: "TestBodyRemoveAttribute/a_in_a_=_1_b_=_false_", src: "a = 1\nb = false\n", name: "a",
    want: [
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRemoveAttribute/a_in_a_=_false_", src: "a = false\n", name: "a",
    want: [
      tok(.endOfFile, "", 0)
    ]),
  .init(
    id: "TestBodyRemoveAttribute/a_in_b_=_false_", src: "b = false\n", name: "a",
    want: [
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let renameAttributeCases: [RenameAttributeCase] = [
  .init(
    id: "TestBodyRenameAttribute/a->b_in_", src: "", oldName: "a", newName: "b",
    want: [
      tok(.endOfFile, "", 0)
    ]),
  .init(
    id: "TestBodyRenameAttribute/a->b_in_a_=_false_", src: "a = false\n", oldName: "a",
    newName: "b",
    want: [
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRenameAttribute/a->b_in_a_=_false_b_=_false_", src: "a = false\nb = false\n",
    oldName: "a", newName: "b",
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "b", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRenameAttribute/b->c_in_a_=_false_", src: "a = false\n", oldName: "b",
    newName: "c",
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.identifier, "false", 1),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let appendBlockCases: [AppendBlockCase] = [
  .init(
    id: "TestBodyAppendBlock/foo_\"foo\"_in_", src: "", blockType: "foo", labels: [],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyAppendBlock/foo_\"foo\"_in_#01", src: "", blockType: "foo", labels: ["bar"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "bar", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyAppendBlock/foo_\"foo\"_in_#02", src: "", blockType: "foo",
    labels: ["bar", "baz"],
    want: [
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "bar", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "baz", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyAppendBlock/foo_\"foo\"_in_bar_{}_", src: "bar {}\n", blockType: "foo", labels: [],
    want: [
      tok(.identifier, "bar", 0),
      tok(.openBrace, "{", 1),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "foo", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]),
]

let removeBlockWants: [[TokenFixture]] = [
  [
    tok(.identifier, "a", 0),
    tok(.equal, "=", 1),
    tok(.numberLiteral, "1", 1),
    tok(.newline, "\n", 0),
    tok(.newline, "\n", 0),
    tok(.identifier, "foo", 0),
    tok(.openBrace, "{", 1),
    tok(.newline, "\n", 0),
    tok(.identifier, "b", 2),
    tok(.equal, "=", 1),
    tok(.numberLiteral, "2", 1),
    tok(.newline, "\n", 0),
    tok(.closeBrace, "}", 0),
    tok(.newline, "\n", 0),
    tok(.identifier, "bar", 0),
    tok(.openBrace, "{", 1),
    tok(.closeBrace, "}", 0),
    tok(.endOfFile, "", 0),
  ],
  [
    tok(.identifier, "a", 0),
    tok(.equal, "=", 1),
    tok(.numberLiteral, "1", 1),
    tok(.newline, "\n", 0),
    tok(.newline, "\n", 0),
    tok(.identifier, "bar", 0),
    tok(.openBrace, "{", 1),
    tok(.closeBrace, "}", 0),
    tok(.endOfFile, "", 0),
  ],
]

let removeNewlineBeforeBlockCases: [RemoveNewlineBeforeBlockCase] = [
  .init(
    id: "TestBodyRemoveNewlineBeforeBlock/#00", src: "\na = 1\n\ncat {\n}\n", blockType: "cat",
    wantReturnValue: true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "1", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "cat", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRemoveNewlineBeforeBlock/#01", src: "\na = 1\n\n\ncat {\n}\n", blockType: "cat",
    wantReturnValue: true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "1", 1),
      tok(.newline, "\n", 0),
      tok(.newline, "\n", 0),
      tok(.identifier, "cat", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRemoveNewlineBeforeBlock/#02", src: "\na = 1\n\n// bat\n// hat\ncat {\n}\n",
    blockType: "cat", wantReturnValue: true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "1", 1),
      tok(.newline, "\n", 0),
      tok(.comment, "// bat\n", 0),
      tok(.comment, "// hat\n", 0),
      tok(.identifier, "cat", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRemoveNewlineBeforeBlock/#03", src: "\na = 1\n\n# bat\n# hat\ncat {\n}\n",
    blockType: "cat", wantReturnValue: true,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "1", 1),
      tok(.newline, "\n", 0),
      tok(.comment, "# bat\n", 0),
      tok(.comment, "# hat\n", 0),
      tok(.identifier, "cat", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
  .init(
    id: "TestBodyRemoveNewlineBeforeBlock/#04", src: "\na = 1\ncat {\n}\n", blockType: "cat",
    wantReturnValue: false,
    want: [
      tok(.identifier, "a", 0),
      tok(.equal, "=", 1),
      tok(.numberLiteral, "1", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "cat", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.endOfFile, "", 0),
    ]),
]
