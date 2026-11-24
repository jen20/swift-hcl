// The expected trees are those of Go HCL.

import Cty
import HCL
import Testing

private let parseConfigCases: [ParseCase<HCLSyntax.Body>] = [
  ParseCase(
    "TestParseConfig/#00", "", 0,
    HCLSyntax.Body(
      range: rg(0, 1, 1, 0, 1, 1),
      endRange: rg(0, 1, 1, 0, 1, 1))
  ),
  ParseCase(
    "TestParseConfig/block_{}_", "block {}\n", 0,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          body: HCLSyntax.Body(
            range: rg(6, 1, 7, 8, 1, 9),
            endRange: rg(8, 1, 9, 8, 1, 9)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          openBraceRange: rg(6, 1, 7, 7, 1, 8),
          closeBraceRange: rg(7, 1, 8, 8, 1, 9))
      ],
      range: rg(0, 1, 1, 9, 2, 1),
      endRange: rg(9, 2, 1, 9, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/block_{}", "block {}", 0,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          body: HCLSyntax.Body(
            range: rg(6, 1, 7, 8, 1, 9),
            endRange: rg(8, 1, 9, 8, 1, 9)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          openBraceRange: rg(6, 1, 7, 7, 1, 8),
          closeBraceRange: rg(7, 1, 8, 8, 1, 9))
      ],
      range: rg(0, 1, 1, 8, 1, 9),
      endRange: rg(8, 1, 9, 8, 1, 9))
  ),
  ParseCase(
    "TestParseConfig/block_{}block_{}_", "block {}block {}\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          body: HCLSyntax.Body(
            range: rg(6, 1, 7, 8, 1, 9),
            endRange: rg(8, 1, 9, 8, 1, 9)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          openBraceRange: rg(6, 1, 7, 7, 1, 8),
          closeBraceRange: rg(7, 1, 8, 8, 1, 9))
      ],
      range: rg(0, 1, 1, 17, 2, 1),
      endRange: rg(17, 2, 1, 17, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/block_{_block_{}_}_", "block { block {} }\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          body: HCLSyntax.Body(
            range: rg(6, 1, 7, 19, 2, 1),
            endRange: rg(19, 2, 1, 19, 2, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          openBraceRange: rg(6, 1, 7, 7, 1, 8),
          closeBraceRange: rg(19, 2, 1, 19, 2, 1))
      ],
      range: rg(0, 1, 1, 19, 2, 1),
      endRange: rg(19, 2, 1, 19, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/block_\"foo\"_{}_", "block \"foo\" {}\n", 0,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["foo"],
          body: HCLSyntax.Body(
            range: rg(12, 1, 13, 14, 1, 15),
            endRange: rg(14, 1, 15, 14, 1, 15)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 11, 1, 12)],
          openBraceRange: rg(12, 1, 13, 13, 1, 14),
          closeBraceRange: rg(13, 1, 14, 14, 1, 15))
      ],
      range: rg(0, 1, 1, 15, 2, 1),
      endRange: rg(15, 2, 1, 15, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/block_foo_{}_", "block foo {}\n", 0,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["foo"],
          body: HCLSyntax.Body(
            range: rg(10, 1, 11, 12, 1, 13),
            endRange: rg(12, 1, 13, 12, 1, 13)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 9, 1, 10)],
          openBraceRange: rg(10, 1, 11, 11, 1, 12),
          closeBraceRange: rg(11, 1, 12, 12, 1, 13))
      ],
      range: rg(0, 1, 1, 13, 2, 1),
      endRange: rg(13, 2, 1, 13, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/block_\"invalid_${not_allowed_here}_foo\"_{}_",
    "block \"invalid ${not_allowed_here} foo\" {}\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["invalid ${ ... } foo"],
          body: HCLSyntax.Body(
            range: rg(40, 1, 41, 42, 1, 43),
            endRange: rg(42, 1, 43, 42, 1, 43)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 39, 1, 40)],
          openBraceRange: rg(40, 1, 41, 41, 1, 42),
          closeBraceRange: rg(41, 1, 42, 42, 1, 43))
      ],
      range: rg(0, 1, 1, 43, 2, 1),
      endRange: rg(43, 2, 1, 43, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/_block_\"invalid\"_1.2_{}_block_\"valid\"_{}_",
    "\nblock \"invalid\" 1.2 {}\nblock \"valid\" {}\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["invalid"],
          body: HCLSyntax.Body(
            range: rg(1, 2, 1, 6, 2, 6),
            endRange: rg(1, 2, 1, 6, 2, 6)),
          typeRange: rg(1, 2, 1, 6, 2, 6),
          labelRanges: [rg(7, 2, 7, 16, 2, 16)],
          openBraceRange: rg(1, 2, 1, 6, 2, 6),
          closeBraceRange: rg(7, 2, 7, 16, 2, 16)),
        HCLSyntax.Block(
          type: "block",
          labels: ["valid"],
          body: HCLSyntax.Body(
            range: rg(38, 3, 15, 40, 3, 17),
            endRange: rg(40, 3, 17, 40, 3, 17)),
          typeRange: rg(24, 3, 1, 29, 3, 6),
          labelRanges: [rg(30, 3, 7, 37, 3, 14)],
          openBraceRange: rg(38, 3, 15, 39, 3, 16),
          closeBraceRange: rg(39, 3, 16, 40, 3, 17)),
      ],
      range: rg(0, 1, 1, 41, 4, 1),
      endRange: rg(41, 4, 1, 41, 4, 1))
  ),
  ParseCase(
    "TestParseConfig/block_\"f\\o\"_{}_", "block \"f\\o\" {}\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["fo"],
          body: HCLSyntax.Body(
            range: rg(12, 1, 13, 14, 1, 15),
            endRange: rg(14, 1, 15, 14, 1, 15)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 11, 1, 12)],
          openBraceRange: rg(12, 1, 13, 13, 1, 14),
          closeBraceRange: rg(13, 1, 14, 14, 1, 15))
      ],
      range: rg(0, 1, 1, 15, 2, 1),
      endRange: rg(15, 2, 1, 15, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/block_\"f\\n\"_{}_", "block \"f\\n\" {}\n", 0,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["f\n"],
          body: HCLSyntax.Body(
            range: rg(12, 1, 13, 14, 1, 15),
            endRange: rg(14, 1, 15, 14, 1, 15)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 11, 1, 12)],
          openBraceRange: rg(12, 1, 13, 13, 1, 14),
          closeBraceRange: rg(13, 1, 14, 14, 1, 15))
      ],
      range: rg(0, 1, 1, 15, 2, 1),
      endRange: rg(15, 2, 1, 15, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_1_", "a = 1\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.LiteralValueExpression(
            value: .number(1), range: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 5, 1, 6),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 6, 2, 1),
      endRange: rg(6, 2, 1, 6, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_1", "a = 1", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.LiteralValueExpression(
            value: .number(1), range: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 5, 1, 6),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 5, 1, 6),
      endRange: rg(5, 1, 6, 5, 1, 6))
  ),
  ParseCase(
    "TestParseConfig/a_=_foo.bar_", "a = foo.bar\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.ScopeTraversalExpression(
            traversal: HCLTraversal(
              "foo", range: rg(4, 1, 5, 7, 1, 8),
              path: [.attribute("bar", range: rg(7, 1, 8, 11, 1, 12))]),
            range: rg(4, 1, 5, 11, 1, 12)),
          range: rg(0, 1, 1, 11, 1, 12),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 12, 2, 1),
      endRange: rg(12, 2, 1, 12, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_foo.0.1.baz_", "a = foo.0.1.baz\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.ScopeTraversalExpression(
            traversal: HCLTraversal(
              "foo", range: rg(4, 1, 5, 7, 1, 8),
              path: [
                .index(.dynamic, range: rg(7, 1, 8, 11, 1, 12)),
                .attribute("baz", range: rg(11, 1, 12, 15, 1, 16)),
              ]),
            range: rg(4, 1, 5, 15, 1, 16)),
          range: rg(0, 1, 1, 15, 1, 16),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 16, 2, 1),
      endRange: rg(16, 2, 1, 16, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_1_#_line_comment_", "a = 1 # line comment\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.LiteralValueExpression(
            value: .number(1), range: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 5, 1, 6),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 21, 2, 1),
      endRange: rg(21, 2, 1, 21, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/_", "\t", 0,
    HCLSyntax.Body(
      range: rg(1, 1, 2, 1, 1, 2),
      endRange: rg(1, 1, 2, 1, 1, 2))
  ),
  ParseCase(
    "TestParseConfig/\\x81", "\\x81", 2,
    HCLSyntax.Body(
      range: rg(0, 1, 1, 1, 1, 2),
      endRange: rg(1, 1, 2, 1, 1, 2))
  ),
  ParseCase(
    "TestParseConfig/a_=_1,", "a = 1,", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.LiteralValueExpression(
            value: .number(1), range: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 5, 1, 6),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 6, 1, 7),
      endRange: rg(6, 1, 7, 6, 1, 7))
  ),
  ParseCase(
    "TestParseConfig/a_=_`str`", "a = `str`", 2,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.LiteralValueExpression(
            value: .dynamic, range: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 3, 1, 4),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 9, 1, 10),
      endRange: rg(9, 1, 10, 9, 1, 10))
  ),
  ParseCase(
    "TestParseConfig/a_=_'str'", "a = 'str'", 2,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.LiteralValueExpression(
            value: .dynamic, range: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 3, 1, 4),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 9, 1, 10),
      endRange: rg(9, 1, 10, 9, 1, 10))
  ),
  ParseCase(
    "TestParseConfig/block_\"unterminated_string_\"name\"_{}",
    "block \"unterminated_string \"name\" {}", 2,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["unterminated_string ", "name", " {}"],
          body: HCLSyntax.Body(
            range: rg(0, 1, 1, 5, 1, 6),
            endRange: rg(0, 1, 1, 5, 1, 6)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [
            rg(6, 1, 7, 28, 1, 29), rg(28, 1, 29, 32, 1, 33), rg(32, 1, 33, 36, 1, 37),
          ],
          openBraceRange: rg(0, 1, 1, 5, 1, 6),
          closeBraceRange: rg(32, 1, 33, 36, 1, 37))
      ],
      range: rg(0, 1, 1, 36, 1, 37),
      endRange: rg(36, 1, 37, 36, 1, 37))
  ),
  ParseCase(
    "TestParseConfig/a_=_a::namespaced::func(data.first.ref.attr)_",
    "a = a::namespaced::func(data.first.ref.attr)\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.FunctionCallExpression(
            name: "a::namespaced::func",
            arguments: [
              HCLSyntax.ScopeTraversalExpression(
                traversal: HCLTraversal(
                  "data", range: rg(24, 1, 25, 28, 1, 29),
                  path: [
                    .attribute("first", range: rg(28, 1, 29, 34, 1, 35)),
                    .attribute("ref", range: rg(34, 1, 35, 38, 1, 39)),
                    .attribute("attr", range: rg(38, 1, 39, 43, 1, 44)),
                  ]),
                range: rg(24, 1, 25, 43, 1, 44))
            ],
            nameRange: rg(4, 1, 5, 23, 1, 24),
            openParenRange: rg(23, 1, 24, 24, 1, 25),
            closeParenRange: rg(43, 1, 44, 44, 1, 45)),
          range: rg(0, 1, 1, 44, 1, 45),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 45, 2, 1),
      endRange: rg(45, 2, 1, 45, 2, 1))
  ),

  ParseCase(
    "TestParseConfig/a_=_partial::namespaced_", "a = partial::namespaced\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.SyntaxErrorExpression(
            placeholder: .dynamic,
            parseDiagnostics: [
              HCLDiagnostic(
                severity: .error, summary: "Missing open parenthesis",
                detail:
                  "Function selector must be followed by an open parenthesis to begin the function call.",
                subject: rg(23, 1, 24, 24, 2, 1),
                context: rg(4, 1, 5, 24, 2, 1))
            ],
            range: rg(4, 1, 5, 24, 2, 1)),
          range: rg(0, 1, 1, 24, 2, 1),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 24, 2, 1),
      endRange: rg(24, 2, 1, 24, 2, 1))
  ),

  ParseCase(
    "TestParseConfig/a_=_partial::_", "a = partial::\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.SyntaxErrorExpression(
            placeholder: .dynamic,
            parseDiagnostics: [
              HCLDiagnostic(
                severity: .error, summary: "Missing function name",
                detail:
                  "Function scope resolution symbol :: must be followed by a function name in this scope.",
                subject: rg(13, 1, 14, 14, 2, 1),
                context: rg(4, 1, 5, 14, 2, 1))
            ],
            range: rg(4, 1, 5, 14, 2, 1)),
          range: rg(0, 1, 1, 14, 2, 1),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 14, 2, 1),
      endRange: rg(14, 2, 1, 14, 2, 1))
  ),

  ParseCase(
    "TestParseConfig/a_=_[for_k,_v_in_foo:_v_if_true]_", "a = [for k, v in foo: v if true]\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.ForExpression(
            keyVariable: "k",
            valueVariable: "v",
            collectionExpression: HCLSyntax.ScopeTraversalExpression(
              traversal: HCLTraversal("foo", range: rg(17, 1, 18, 20, 1, 21)),
              range: rg(17, 1, 18, 20, 1, 21)),
            keyExpression: nil,
            valueExpression: HCLSyntax.ScopeTraversalExpression(
              traversal: HCLTraversal("v", range: rg(22, 1, 23, 23, 1, 24)),
              range: rg(22, 1, 23, 23, 1, 24)),
            conditionExpression: HCLSyntax.LiteralValueExpression(
              value: .true, range: rg(27, 1, 28, 31, 1, 32)),
            range: rg(4, 1, 5, 32, 1, 33),
            openRange: rg(4, 1, 5, 5, 1, 6),
            closeRange: rg(31, 1, 32, 32, 1, 33)),
          range: rg(0, 1, 1, 32, 1, 33),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 33, 2, 1),
      endRange: rg(33, 2, 1, 33, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_[for_k,_v_in_foo:_k_=>_v..._if_true]_",
    "a = [for k, v in foo: k => v... if true]\n", 2,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.ForExpression(
            keyVariable: "k",
            valueVariable: "v",
            collectionExpression: HCLSyntax.ScopeTraversalExpression(
              traversal: HCLTraversal("foo", range: rg(17, 1, 18, 20, 1, 21)),
              range: rg(17, 1, 18, 20, 1, 21)),
            keyExpression: HCLSyntax.ScopeTraversalExpression(
              traversal: HCLTraversal("k", range: rg(22, 1, 23, 23, 1, 24)),
              range: rg(22, 1, 23, 23, 1, 24)),
            valueExpression: HCLSyntax.ScopeTraversalExpression(
              traversal: HCLTraversal("v", range: rg(27, 1, 28, 28, 1, 29)),
              range: rg(27, 1, 28, 28, 1, 29)),
            conditionExpression: HCLSyntax.LiteralValueExpression(
              value: .true, range: rg(35, 1, 36, 39, 1, 40)),
            groupsValuesByKey: true,
            range: rg(4, 1, 5, 40, 1, 41),
            openRange: rg(4, 1, 5, 5, 1, 6),
            closeRange: rg(39, 1, 40, 40, 1, 41)),
          range: rg(0, 1, 1, 40, 1, 41),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 41, 2, 1),
      endRange: rg(41, 2, 1, 41, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_sort(data.first.ref.attr)[count.index]_",
    "a = sort(data.first.ref.attr)[count.index]\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.IndexExpression(
            collection: HCLSyntax.FunctionCallExpression(
              name: "sort",
              arguments: [
                HCLSyntax.ScopeTraversalExpression(
                  traversal: HCLTraversal(
                    "data", range: rg(9, 1, 10, 13, 1, 14),
                    path: [
                      .attribute("first", range: rg(13, 1, 14, 19, 1, 20)),
                      .attribute("ref", range: rg(19, 1, 20, 23, 1, 24)),
                      .attribute("attr", range: rg(23, 1, 24, 28, 1, 29)),
                    ]),
                  range: rg(9, 1, 10, 28, 1, 29))
              ],
              nameRange: rg(4, 1, 5, 8, 1, 9),
              openParenRange: rg(8, 1, 9, 9, 1, 10),
              closeParenRange: rg(28, 1, 29, 29, 1, 30)),
            key: HCLSyntax.ScopeTraversalExpression(
              traversal: HCLTraversal(
                "count", range: rg(30, 1, 31, 35, 1, 36),
                path: [.attribute("index", range: rg(35, 1, 36, 41, 1, 42))]),
              range: rg(30, 1, 31, 41, 1, 42)),
            range: rg(4, 1, 5, 42, 1, 43),
            openRange: rg(29, 1, 30, 30, 1, 31),
            bracketRange: rg(29, 1, 30, 42, 1, 43)),
          range: rg(0, 1, 1, 42, 1, 43),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 43, 2, 1),
      endRange: rg(43, 2, 1, 43, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_{_b_=_c._}", "a = { b = c. }", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.ObjectConstructorExpression(
            items: [
              HCLSyntax.ObjectConstructorItem(
                keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                  wrapped: HCLSyntax.ScopeTraversalExpression(
                    traversal: HCLTraversal("b", range: rg(6, 1, 7, 7, 1, 8)),
                    range: rg(6, 1, 7, 7, 1, 8))),
                valueExpression: HCLSyntax.SyntaxErrorExpression(
                  placeholder: .dynamic,
                  parseDiagnostics: [
                    HCLDiagnostic(
                      severity: .error, summary: "Invalid attribute name",
                      detail: "An attribute name is required after a dot.",
                      subject: rg(13, 1, 14, 14, 1, 15))
                  ],
                  range: rg(10, 1, 11, 12, 1, 13)))
            ],
            range: rg(4, 1, 5, 14, 1, 15),
            openRange: rg(4, 1, 5, 5, 1, 6)),
          range: rg(0, 1, 1, 14, 1, 15),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 14, 1, 15),
      endRange: rg(14, 1, 15, 14, 1, 15))
  ),
  // The cases with a template or a heredoc in their input.
  ParseCase(
    "TestParseConfig/a_=_\"hello_${true}\"_", "a = \"hello ${true}\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello "), range: rg(5, 1, 6, 11, 1, 12)),
              HCLSyntax.LiteralValueExpression(value: .true, range: rg(13, 1, 14, 17, 1, 18)),
            ],
            range: rg(4, 1, 5, 19, 1, 20)),
          range: rg(0, 1, 1, 19, 1, 20),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 20, 2, 1),
      endRange: rg(20, 2, 1, 20, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello_$${true}\"_", "a = \"hello $${true}\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello ${true}"), range: rg(5, 1, 6, 19, 1, 20))
            ],
            range: rg(4, 1, 5, 20, 1, 21)),
          range: rg(0, 1, 1, 20, 1, 21),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 21, 2, 1),
      endRange: rg(21, 2, 1, 21, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello_%%{true}\"_", "a = \"hello %%{true}\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello %{true}"), range: rg(5, 1, 6, 19, 1, 20))
            ],
            range: rg(4, 1, 5, 20, 1, 21)),
          range: rg(0, 1, 1, 20, 1, 21),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 21, 2, 1),
      endRange: rg(21, 2, 1, 21, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello_$$\"_", "a = \"hello $$\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello $$"), range: rg(5, 1, 6, 13, 1, 14))
            ],
            range: rg(4, 1, 5, 14, 1, 15)),
          range: rg(0, 1, 1, 14, 1, 15),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 15, 2, 1),
      endRange: rg(15, 2, 1, 15, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello_$\"_", "a = \"hello $\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello $"), range: rg(5, 1, 6, 12, 1, 13))
            ],
            range: rg(4, 1, 5, 13, 1, 14)),
          range: rg(0, 1, 1, 13, 1, 14),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 14, 2, 1),
      endRange: rg(14, 2, 1, 14, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello_%%\"_", "a = \"hello %%\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello %%"), range: rg(5, 1, 6, 13, 1, 14))
            ],
            range: rg(4, 1, 5, 14, 1, 15)),
          range: rg(0, 1, 1, 14, 1, 15),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 15, 2, 1),
      endRange: rg(15, 2, 1, 15, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello_%\"_", "a = \"hello %\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello %"), range: rg(5, 1, 6, 12, 1, 13))
            ],
            range: rg(4, 1, 5, 13, 1, 14)),
          range: rg(0, 1, 1, 13, 1, 14),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 14, 2, 1),
      endRange: rg(14, 2, 1, 14, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"hello!\"_", "a = \"hello!\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("hello!"), range: rg(5, 1, 6, 11, 1, 12))
            ],
            range: rg(4, 1, 5, 12, 1, 13)),
          range: rg(0, 1, 1, 12, 1, 13),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 13, 2, 1),
      endRange: rg(13, 2, 1, 13, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\u2022\"_", "a = \"\\u2022\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(value: .string("•"), range: rg(5, 1, 6, 11, 1, 12))
            ],
            range: rg(4, 1, 5, 12, 1, 13)),
          range: rg(0, 1, 1, 12, 1, 13),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 13, 2, 1),
      endRange: rg(13, 2, 1, 13, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\uu2022\"_", "a = \"\\uu2022\"\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("\\uu2022"), range: rg(5, 1, 6, 12, 1, 13))
            ],
            range: rg(4, 1, 5, 13, 1, 14)),
          range: rg(0, 1, 1, 13, 1, 14),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 14, 2, 1),
      endRange: rg(14, 2, 1, 14, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\U0001d11e\"_", "a = \"\\U0001d11e\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(value: .string("𝄞"), range: rg(5, 1, 6, 15, 1, 16))
            ],
            range: rg(4, 1, 5, 16, 1, 17)),
          range: rg(0, 1, 1, 16, 1, 17),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 17, 2, 1),
      endRange: rg(17, 2, 1, 17, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\u0001d11e\"_", "a = \"\\u0001d11e\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("\u{1}d11e"), range: rg(5, 1, 6, 15, 1, 16))
            ],
            range: rg(4, 1, 5, 16, 1, 17)),
          range: rg(0, 1, 1, 16, 1, 17),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 17, 2, 1),
      endRange: rg(17, 2, 1, 17, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\U2022\"_", "a = \"\\U2022\"\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("\\U2022"), range: rg(5, 1, 6, 11, 1, 12))
            ],
            range: rg(4, 1, 5, 12, 1, 13)),
          range: rg(0, 1, 1, 12, 1, 13),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 13, 2, 1),
      endRange: rg(13, 2, 1, 13, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\u20m2\"_", "a = \"\\u20m2\"\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("\\u20m2"), range: rg(5, 1, 6, 11, 1, 12))
            ],
            range: rg(4, 1, 5, 12, 1, 13)),
          range: rg(0, 1, 1, 12, 1, 13),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 13, 2, 1),
      endRange: rg(13, 2, 1, 13, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\U00300000\"_", "a = \"\\U00300000\"\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("\\U00300000"), range: rg(5, 1, 6, 15, 1, 16))
            ],
            range: rg(4, 1, 5, 16, 1, 17)),
          range: rg(0, 1, 1, 16, 1, 17),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 17, 2, 1),
      endRange: rg(17, 2, 1, 17, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"\\Ub2705550\"_", "a = \"\\Ub2705550\"\n", 1,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("\\Ub2705550"), range: rg(5, 1, 6, 15, 1, 16))
            ],
            range: rg(4, 1, 5, 16, 1, 17)),
          range: rg(0, 1, 1, 16, 1, 17),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 17, 2, 1),
      endRange: rg(17, 2, 1, 17, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_<<EOT_Hello_EOT_b_=_\"Hi\"", "a = <<EOT\nHello\nEOT\nb = \"Hi\"", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("Hello\n"), range: rg(10, 2, 1, 16, 3, 1))
            ],
            range: rg(4, 1, 5, 19, 3, 4)),
          range: rg(0, 1, 1, 19, 3, 4),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4)),
        "b": HCLSyntax.Attribute(
          name: "b",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(value: .string("Hi"), range: rg(25, 4, 6, 27, 4, 8))
            ],
            range: rg(24, 4, 5, 28, 4, 9)),
          range: rg(20, 4, 1, 28, 4, 9),
          nameRange: rg(20, 4, 1, 21, 4, 2),
          equalsRange: rg(22, 4, 3, 23, 4, 4)),
      ],
      range: rg(0, 1, 1, 28, 4, 9),
      endRange: rg(28, 4, 9, 28, 4, 9))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"${var.public_subnets[count.index]}\"_",
    "a = \"${var.public_subnets[count.index]}\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.InterpolationExpression(
            wrapped: HCLSyntax.IndexExpression(
              collection: HCLSyntax.ScopeTraversalExpression(
                traversal: HCLTraversal(
                  "var", range: rg(7, 1, 8, 10, 1, 11),
                  path: [.attribute("public_subnets", range: rg(10, 1, 11, 25, 1, 26))]),
                range: rg(7, 1, 8, 25, 1, 26)),
              key: HCLSyntax.ScopeTraversalExpression(
                traversal: HCLTraversal(
                  "count", range: rg(26, 1, 27, 31, 1, 32),
                  path: [.attribute("index", range: rg(31, 1, 32, 37, 1, 38))]),
                range: rg(26, 1, 27, 37, 1, 38)),
              range: rg(7, 1, 8, 38, 1, 39),
              openRange: rg(25, 1, 26, 26, 1, 27),
              bracketRange: rg(25, 1, 26, 38, 1, 39)),
            range: rg(4, 1, 5, 40, 1, 41)),
          range: rg(0, 1, 1, 40, 1, 41),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 41, 2, 1),
      endRange: rg(41, 2, 1, 41, 2, 1))
  ),
  ParseCase(
    "TestParseConfig/a_=_\"${var.public_subnets[*]}\"_", "a = \"${var.public_subnets[*]}\"\n", 0,
    HCLSyntax.Body(
      attributes: [
        "a": HCLSyntax.Attribute(
          name: "a",
          expression: HCLSyntax.InterpolationExpression(
            wrapped: HCLSyntax.SplatExpression(
              source: HCLSyntax.ScopeTraversalExpression(
                traversal: HCLTraversal(
                  "var", range: rg(7, 1, 8, 10, 1, 11),
                  path: [.attribute("public_subnets", range: rg(10, 1, 11, 25, 1, 26))]),
                range: rg(7, 1, 8, 25, 1, 26)),
              each: HCLSyntax.AnonymousSymbolExpression(range: rg(25, 1, 26, 28, 1, 29)),
              item: HCLSyntax.AnonymousSymbolExpression(range: rg(25, 1, 26, 28, 1, 29)),
              range: rg(7, 1, 8, 28, 1, 29),
              markerRange: rg(25, 1, 26, 28, 1, 29)),
            range: rg(4, 1, 5, 30, 1, 31)),
          range: rg(0, 1, 1, 30, 1, 31),
          nameRange: rg(0, 1, 1, 1, 1, 2),
          equalsRange: rg(2, 1, 3, 3, 1, 4))
      ],
      range: rg(0, 1, 1, 31, 2, 1),
      endRange: rg(31, 2, 1, 31, 2, 1))
  ),
]

private let parseConfigDiagnosticsCases: [(id: String, input: String, want: HCLDiagnostics)] = [
  (
    "unclosed multi-line block (no contents)",
    "blah {\n",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unclosed configuration block",
        detail:
          "There is no closing brace for this block before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: rg(5, 1, 6, 6, 1, 7, file: "test.hcl"))
    ]
  ),
  (
    "unclosed multi-line block (after one argument)",
    "blah {\n  a = 1\n",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unclosed configuration block",
        detail:
          "There is no closing brace for this block before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: rg(5, 1, 6, 6, 1, 7, file: "test.hcl"))
    ]
  ),
  (
    "unclosed single-line block (no contents)",
    "blah {",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unclosed configuration block",
        detail:
          "There is no closing brace for this block before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: rg(5, 1, 6, 6, 1, 7, file: "test.hcl"))
    ]
  ),
  (
    "unclosed single-line block (after its argument)",
    "blah { a = 1",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unclosed configuration block",
        detail:
          "There is no closing brace for this block before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: rg(5, 1, 6, 6, 1, 7, file: "test.hcl"),
        // Here the parser finds the error in a place where it also knows a
        // context.
        context: rg(0, 1, 1, 6, 1, 7, file: "test.hcl"))
    ]
  ),
  (
    "unclosed function call",
    "foo = boop(\"a\"",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unterminated function call",
        detail:
          "There is no closing parenthesis for this function call before the end of the file. This may be caused by incorrect parenthesis nesting elsewhere in this file.",
        subject: rg(6, 1, 7, 11, 1, 12, file: "test.hcl"))
    ]
  ),
  (
    "unclosed grouping parentheses",
    "foo = (1",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unbalanced parentheses",
        detail: "Expected a closing parenthesis to terminate the expression.",
        subject: rg(8, 1, 9, 8, 1, 9, file: "test.hcl"),
        context: rg(6, 1, 7, 8, 1, 9, file: "test.hcl"))
    ]
  ),
  (
    "unclosed template interpolation at EOF",
    "foo = \"${a",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unclosed template interpolation sequence",
        detail:
          "There is no closing brace for this interpolation sequence before the end of the file. This might be caused by incorrect nesting inside the given expression.",
        subject: rg(7, 1, 8, 9, 1, 10, file: "test.hcl"))
    ]
  ),
  (
    "unclosed quoted template interpolation at closing quote",
    "foo = \"${a\"",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unclosed template interpolation sequence",
        detail:
          "There is no closing brace for this interpolation sequence before the end of the quoted template. This might be caused by incorrect nesting inside the given expression.",
        subject: rg(7, 1, 8, 9, 1, 10, file: "test.hcl"))
    ]
  ),
  (
    "unclosed quoted template at literal part",
    "foo = \"${a}",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unterminated template string",
        detail: "No closing marker was found for the string.",
        subject: rg(11, 1, 12, 11, 1, 12, file: "test.hcl"),
        context: rg(7, 1, 8, 11, 1, 12, file: "test.hcl"))
    ]
  ),
  (
    "unclosed function call (before any argument)",
    "foo = foo(",
    [
      HCLDiagnostic(
        severity: .error, summary: "Missing expression",
        detail: "Expected the start of an expression, but found the end of the file.",
        subject: rg(10, 1, 11, 10, 1, 11, file: "test.hcl"))
    ]
  ),
  (
    "unclosed object constructor (before element separator)",
    "foo = { a = 1",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unterminated object constructor expression",
        detail:
          "There is no corresponding closing brace before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: rg(6, 1, 7, 7, 1, 8, file: "test.hcl"))
    ]
  ),
  (
    "unclosed object constructor (before equals)",
    "foo = { a ",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unterminated object constructor expression",
        detail:
          "There is no corresponding closing brace before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: rg(6, 1, 7, 7, 1, 8, file: "test.hcl"))
    ]
  ),
  (
    "unclosed tuple constructor (before element separator)",
    "foo = [ a",
    [
      HCLDiagnostic(
        severity: .error, summary: "Unterminated tuple constructor expression",
        detail:
          "There is no corresponding closing bracket before the end of the file. This may be caused by incorrect bracket nesting elsewhere in this file.",
        subject: rg(6, 1, 7, 7, 1, 8, file: "test.hcl"))
    ]
  ),
  (
    "unclosed object constructor (before any expression)",
    "foo = {",
    [
      HCLDiagnostic(
        severity: .error, summary: "Missing expression",
        detail:
          "Expected the start of an expression, but found the end of the file.",
        subject: rg(7, 1, 8, 7, 1, 8, file: "test.hcl"))
    ]
  ),
  (
    "unclosed tuple constructor (before any expression)",
    "foo = [",
    [
      HCLDiagnostic(
        severity: .error, summary: "Missing expression",
        detail:
          "Expected the start of an expression, but found the end of the file.",
        subject: rg(7, 1, 8, 7, 1, 8, file: "test.hcl"))
    ]
  ),
]

// These cases compare the trees with no diagnostic count.
private let incompleteFunctionCallCases: [ParseCase<HCLSyntax.Body>] = [
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/0", "attr = object({ foo = })\nattr2 = \"foo\"\n", 1,
    HCLSyntax.Body(
      attributes: [
        "attr": HCLSyntax.Attribute(
          name: "attr",
          expression: HCLSyntax.FunctionCallExpression(
            name: "object",
            arguments: [
              HCLSyntax.ObjectConstructorExpression(
                items: [
                  HCLSyntax.ObjectConstructorItem(
                    keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                      wrapped: HCLSyntax.ScopeTraversalExpression(
                        traversal: HCLTraversal("foo", range: rg(16, 1, 17, 19, 1, 20)),
                        range: rg(16, 1, 17, 19, 1, 20))),
                    valueExpression: HCLSyntax.LiteralValueExpression(
                      value: .dynamic, range: rg(22, 1, 23, 23, 1, 24)))
                ],
                range: rg(14, 1, 15, 23, 1, 24),
                openRange: rg(14, 1, 15, 15, 1, 16))
            ],
            nameRange: rg(7, 1, 8, 13, 1, 14),
            openParenRange: rg(13, 1, 14, 14, 1, 15),
            closeParenRange: rg(23, 1, 24, 24, 1, 25)),
          range: rg(0, 1, 1, 24, 1, 25),
          nameRange: rg(0, 1, 1, 4, 1, 5),
          equalsRange: rg(5, 1, 6, 6, 1, 7)),
        "attr2": HCLSyntax.Attribute(
          name: "attr2",
          expression: HCLSyntax.TemplateExpression(
            parts: [
              HCLSyntax.LiteralValueExpression(
                value: .string("foo"), range: rg(34, 2, 10, 37, 2, 13))
            ],
            range: rg(33, 2, 9, 38, 2, 14)),
          range: rg(25, 2, 1, 38, 2, 14),
          nameRange: rg(25, 2, 1, 30, 2, 6),
          equalsRange: rg(31, 2, 7, 32, 2, 8)),
      ],
      range: rg(0, 1, 1, 39, 3, 1),
      endRange: rg(39, 3, 1, 39, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/1", "block \"label\" {\n  attr = object(\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.LiteralValueExpression(value: .dynamic, range: rg(33, 3, 1, 33, 3, 1))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 33, 3, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 33, 3, 1),
            endRange: rg(33, 3, 1, 33, 3, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(33, 3, 1, 33, 3, 1))
      ],
      range: rg(0, 1, 1, 33, 3, 1),
      endRange: rg(33, 3, 1, 33, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/2", "block \"label\" {\n\t\t  attr = object({\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [],
                      range: rg(34, 2, 19, 36, 3, 1),
                      openRange: rg(34, 2, 19, 35, 2, 20))
                  ],
                  nameRange: rg(27, 2, 12, 33, 2, 18),
                  openParenRange: rg(33, 2, 18, 34, 2, 19),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(20, 2, 5, 36, 3, 1),
                nameRange: rg(20, 2, 5, 24, 2, 9),
                equalsRange: rg(25, 2, 10, 26, 2, 11))
            ],
            range: rg(14, 1, 15, 36, 3, 1),
            endRange: rg(36, 3, 1, 36, 3, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(36, 3, 1, 36, 3, 1))
      ],
      range: rg(0, 1, 1, 36, 3, 1),
      endRange: rg(36, 3, 1, 36, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/3", "block \"label\" {\n  attr = object({ foo\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [],
                      range: rg(32, 2, 17, 38, 3, 1),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 38, 3, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 38, 3, 1),
            endRange: rg(38, 3, 1, 38, 3, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(38, 3, 1, 38, 3, 1))
      ],
      range: rg(0, 1, 1, 38, 3, 1),
      endRange: rg(38, 3, 1, 38, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/4", "block \"label\" {\n  attr = object({ foo =\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(34, 2, 19, 37, 2, 22)),
                              range: rg(34, 2, 19, 37, 2, 22))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(39, 2, 24, 40, 3, 1)))
                      ],
                      range: rg(32, 2, 17, 40, 3, 1),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 40, 3, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 40, 3, 1),
            endRange: rg(40, 3, 1, 40, 3, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(40, 3, 1, 40, 3, 1))
      ],
      range: rg(0, 1, 1, 40, 3, 1),
      endRange: rg(40, 3, 1, 40, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/5", "block \"label\" {\n  attr = object({ foo = }\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(34, 2, 19, 37, 2, 22)),
                              range: rg(34, 2, 19, 37, 2, 22))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(40, 2, 25, 41, 2, 26)))
                      ],
                      range: rg(32, 2, 17, 41, 2, 26),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 42, 3, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 42, 3, 1),
            endRange: rg(42, 3, 1, 42, 3, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(42, 3, 1, 42, 3, 1))
      ],
      range: rg(0, 1, 1, 42, 3, 1),
      endRange: rg(42, 3, 1, 42, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/6", "block \"label\" {\n  attr = object({ foo = })\n",
    1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(34, 2, 19, 37, 2, 22)),
                              range: rg(34, 2, 19, 37, 2, 22))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(40, 2, 25, 41, 2, 26)))
                      ],
                      range: rg(32, 2, 17, 41, 2, 26),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(41, 2, 26, 42, 2, 27)),
                range: rg(18, 2, 3, 42, 2, 27),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 43, 3, 1),
            endRange: rg(43, 3, 1, 43, 3, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(43, 3, 1, 43, 3, 1))
      ],
      range: rg(0, 1, 1, 43, 3, 1),
      endRange: rg(43, 3, 1, 43, 3, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/7",
    "block \"label\" {\n  attr = object({\n    foo =\n\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(38, 3, 5, 41, 3, 8)),
                              range: rg(38, 3, 5, 41, 3, 8))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(43, 3, 10, 44, 4, 1)))
                      ],
                      range: rg(32, 2, 17, 45, 5, 1),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 45, 5, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 45, 5, 1),
            endRange: rg(45, 5, 1, 45, 5, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(45, 5, 1, 45, 5, 1))
      ],
      range: rg(0, 1, 1, 45, 5, 1),
      endRange: rg(45, 5, 1, 45, 5, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/8",
    "block \"label\" {\n  attr = object({\n    foo =\n\nanother_block {\n\n}\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(38, 3, 5, 41, 3, 8)),
                              range: rg(38, 3, 5, 41, 3, 8))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(43, 3, 10, 44, 4, 1)))
                      ],
                      range: rg(32, 2, 17, 64, 8, 1),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 64, 8, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 64, 8, 1),
            endRange: rg(64, 8, 1, 64, 8, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(64, 8, 1, 64, 8, 1))
      ],
      range: rg(0, 1, 1, 64, 8, 1),
      endRange: rg(64, 8, 1, 64, 8, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/9",
    "block \"label\" {\n  attr = object({\n    foo =\n  }\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(38, 3, 5, 41, 3, 8)),
                              range: rg(38, 3, 5, 41, 3, 8))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(43, 3, 10, 44, 4, 1)))
                      ],
                      range: rg(32, 2, 17, 47, 4, 4),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(0, 0, 0, 0, 0, 0)),
                range: rg(18, 2, 3, 48, 5, 1),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 48, 5, 1),
            endRange: rg(48, 5, 1, 48, 5, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(48, 5, 1, 48, 5, 1))
      ],
      range: rg(0, 1, 1, 48, 5, 1),
      endRange: rg(48, 5, 1, 48, 5, 1))
  ),
  ParseCase(
    "TestParseConfig_incompleteFunctionCall/10",
    "block \"label\" {\n  attr = object({\n    foo =\n  })\n", 1,
    HCLSyntax.Body(
      blocks: [
        HCLSyntax.Block(
          type: "block",
          labels: ["label"],
          body: HCLSyntax.Body(
            attributes: [
              "attr": HCLSyntax.Attribute(
                name: "attr",
                expression: HCLSyntax.FunctionCallExpression(
                  name: "object",
                  arguments: [
                    HCLSyntax.ObjectConstructorExpression(
                      items: [
                        HCLSyntax.ObjectConstructorItem(
                          keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
                            wrapped: HCLSyntax.ScopeTraversalExpression(
                              traversal: HCLTraversal("foo", range: rg(38, 3, 5, 41, 3, 8)),
                              range: rg(38, 3, 5, 41, 3, 8))),
                          valueExpression: HCLSyntax.LiteralValueExpression(
                            value: .dynamic, range: rg(43, 3, 10, 44, 4, 1)))
                      ],
                      range: rg(32, 2, 17, 47, 4, 4),
                      openRange: rg(32, 2, 17, 33, 2, 18))
                  ],
                  nameRange: rg(25, 2, 10, 31, 2, 16),
                  openParenRange: rg(31, 2, 16, 32, 2, 17),
                  closeParenRange: rg(47, 4, 4, 48, 4, 5)),
                range: rg(18, 2, 3, 48, 4, 5),
                nameRange: rg(18, 2, 3, 22, 2, 7),
                equalsRange: rg(23, 2, 8, 24, 2, 9))
            ],
            range: rg(14, 1, 15, 49, 5, 1),
            endRange: rg(49, 5, 1, 49, 5, 1)),
          typeRange: rg(0, 1, 1, 5, 1, 6),
          labelRanges: [rg(6, 1, 7, 13, 1, 14)],
          openBraceRange: rg(14, 1, 15, 15, 1, 16),
          closeBraceRange: rg(49, 5, 1, 49, 5, 1))
      ],
      range: rg(0, 1, 1, 49, 5, 1),
      endRange: rg(49, 5, 1, 49, 5, 1))
  ),
]

@Suite struct HCLSyntaxParserTests {
  @Test("TestParseConfig", arguments: parseConfigCases)
  func parseConfig(_ test: ParseCase<HCLSyntax.Body>) throws {
    let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(test.input.utf8), filename: "")
      .pair
    #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
    let body = try #require(file.body as? HCLSyntax.Body)
    #expect(dumpTree(body) == dumpTree(test.want))
  }

  @Test("TestParseConfig_incompleteFunctionCall", arguments: incompleteFunctionCallCases)
  func incompleteFunctionCall(_ test: ParseCase<HCLSyntax.Body>) throws {
    let (file, _) = HCLSyntax.parseConfiguration(Array(test.input.utf8), filename: "").pair
    let body = try #require(file.body as? HCLSyntax.Body)
    #expect(dumpTree(body) == dumpTree(test.want))
  }

  @Test("TestParseConfigDiagnostics", arguments: parseConfigDiagnosticsCases)
  func parseConfigDiagnostics(_ test: (id: String, input: String, want: HCLDiagnostics)) {
    let (_, diagnostics) = HCLSyntax.parseConfiguration(
      Array(test.input.utf8), filename: "test.hcl"
    ).pair
    #expect(dumpDiagnostics(diagnostics) == dumpDiagnostics(test.want))
  }
}

// More tests of the parser.
@Suite struct HCLSyntaxParserExtraTests {
  private func literal(_ source: String) -> (String, [String]) {
    let (tokens, _) = HCLSyntax.lexConfiguration(Array("\"\(source)\"".utf8), filename: "").pair
    let (string, diagnostics) = tokens[1].decodedString!.pair
    return (string, diagnostics.map(\.detail))
  }

  @Test func stringLiteralEscapes() {
    #expect(literal(#"a\n\r\t\"\\b"#) == ("a\n\r\t\"\\b", []))
    #expect(literal(#"é\U0001F600"#) == ("é😀", []))
    #expect(literal("$${") == ("${", []))
    #expect(literal("%%{") == ("%{", []))
    #expect(literal(#"\x"#) == ("x", [#"The symbol "x" is not a valid escape sequence selector."#]))
    #expect(literal(#"\uD800"#) == (#"\uD800"#, ["Cannot encode character U+d800 in UTF-8."]))
    #expect(
      literal(#"\U00110000"#) == (#"\U00110000"#, ["Cannot encode character U+110000 in UTF-8."]))
    #expect(
      literal(#"\u12"#)
        == (#"\u12"#, [#"The \u escape sequence must be followed by four hexadecimal digits."#]))
    #expect(
      literal(#"\U1234"#)
        == (#"\U1234"#, [#"The \U escape sequence must be followed by eight hexadecimal digits."#]))

    // A string literal outside quotes keeps backslashes.
    let (tokens, _) = HCLSyntax.lexTemplate(Array(#"a\nb"#.utf8), filename: "").pair
    #expect(tokens[0].decodedString?.value == #"a\nb"#)
  }

  @Test func bodyDiagnostics() {
    func summaries(_ source: String) -> [String] {
      HCLSyntax.parseConfiguration(Array(source.utf8), filename: "").diagnostics.map(\.summary)
    }
    #expect(summaries("a = 1\na = 2\n") == ["Attribute redefined"])
    #expect(
      HCLSyntax.parseConfiguration(Array("a = 1\na = 2\n".utf8), filename: "f").diagnostics.first?
        .detail
        == "The argument \"a\" was already set at f:1,1-2. Each argument may be set only once.")
    #expect(summaries("\"a\" = 1\n") == ["Invalid argument name"])
    #expect(summaries("a b = 1\n") == ["Invalid block definition"])
    #expect(summaries("a \"x\"\n{}\n") == ["Invalid block definition"])
    #expect(summaries("a \"x\" 1 {}\n") == ["Invalid block definition"])
    #expect(summaries("a\n") == ["Argument or block definition required"])
    #expect(summaries("a { b = 1, c = 2 }\n") == ["Invalid single-argument block definition"])
    #expect(summaries("a { b = 1\n}\n") == ["Invalid single-argument block definition"])
    #expect(summaries("a { b = 1 c }\n") == ["Invalid single-argument block definition"])
    #expect(summaries("a { b {} }\n") == ["Argument definition required"])
    #expect(summaries("a { 1 }\n") == ["Argument or block definition required"])
    #expect(summaries("a { b }\n") == ["Argument or block definition required"])
    #expect(summaries("a {} b\n") == ["Missing newline after block definition"])
    #expect(summaries("a = 1 2\n") == ["Missing newline after argument"])
    #expect(summaries("a = \n") == ["Invalid expression"])
    #expect(summaries("a = ") == ["Missing expression"])
    #expect(summaries("a = b[1\n") == ["Missing close bracket on index"])
    #expect(summaries("a = b.0.1\n") == ["Invalid legacy index syntax"])
  }

  @Test func parseExpressionDiagnostics() {
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      Array("a\n.b\n[0]".utf8), filename: ""
    ).pair
    #expect(diagnostics.isEmpty)
    #expect((expression as? HCLSyntax.ScopeTraversalExpression)?.traversal.path.count == 2)

    let (_, extra) = HCLSyntax.parseExpression(Array("a b".utf8), filename: "").pair
    #expect(extra.map(\.summary) == ["Extra characters after expression"])
  }
}
