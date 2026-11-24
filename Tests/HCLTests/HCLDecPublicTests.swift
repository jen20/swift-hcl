// Each case is named by its two-digit index.

import Cty
import HCL
import Testing

struct DecodeCase: Sendable, CustomTestStringConvertible {
  var config: String
  var spec: HCLSpec
  var context: HCLEvaluationContext?
  var want: CtyValue
  var diagnosticCount: Int

  init(
    _ config: String, _ spec: HCLSpec, _ context: HCLEvaluationContext?,
    _ want: CtyValue,
    _ diagnosticCount: Int
  ) {
    self.config = config
    self.spec = spec
    self.context = context
    self.want = want
    self.diagnosticCount = diagnosticCount
  }

  var testDescription: String { config.debugDescription }
}

private let decodeCases: [DecodeCase] = try! [
  DecodeCase("", .object([:]), nil, .emptyObject, 0),
  // attribute named "a" is not expected here
  DecodeCase("a = 1\n", .object([:]), nil, .emptyObject, 1),
  DecodeCase(
    "a = 1\n", ["a": .attribute("a", as: .number)],
    nil,
    .object(["a": .number(1)]), 0),
  DecodeCase("a = 1\n", .attribute("a", as: .number), nil, .number(1), 0),
  DecodeCase(
    "a = 1\n",
    .attribute("a", as: .number).defaulting(to: .constant(.number(10))),
    nil, .number(1), 0),
  DecodeCase(
    "",
    .attribute("a", as: .number).defaulting(to: .constant(.number(10))),
    nil, .number(10), 0),
  DecodeCase(
    "a = 1\n",
    [
      "foo": .attribute("a", as: .number).defaulting(to: .constant(.number(10)))
    ],
    nil, .object(["foo": .number(1)]), 0),
  DecodeCase("a = \"1\"\n", .attribute("a", as: .number), nil, .number(1), 0),
  // incorrect type - number required.
  DecodeCase(
    "a = true\n", .attribute("a", as: .number), nil, .unknown(.number), 1),
  // attribute "a" is required
  DecodeCase(
    "", .attribute("a", as: .number, isRequired: true), nil, .null(.number), 1),
  DecodeCase(
    "", .attribute("a", as: .object(["attr": .string], optional: ["attr"])),
    nil,
    .null(.object(["attr": .string])), 0),

  DecodeCase(
    "\nb {\n}\n", .block("b", content: .object([:])), nil,
    .emptyObject, 0
  ),
  DecodeCase(
    "\nb \"baz\" {\n}\n",
    .block("b", content: .label(0, named: "name")),
    nil,
    .string("baz"), 0),
  // duplicate "b" block
  DecodeCase(
    "\nb \"baz\" {}\nb \"foo\" {}\n",
    .block("b", content: .label(0, named: "name")),
    nil,
    .string("baz"), 1),
  // missing name label
  DecodeCase(
    "\nb {\n}\n",
    .block("b", content: .label(0, named: "name")),
    nil,
    .null(.string), 1),
  DecodeCase(
    "", .block("b", content: .object([:])), nil,
    .null(.emptyObject), 0),
  // blocks of type "a" are not supported
  DecodeCase(
    "a {}\n", .block("b", content: .object([:])), nil,
    .null(.emptyObject), 1),
  // a block of type "b" is required
  DecodeCase(
    "", .block("b", isRequired: true, content: .object([:])), nil,
    .null(.emptyObject), 1),
  // only one "b" block is allowed
  DecodeCase(
    "\nb {}\nb {}\n",
    .block("b", isRequired: true, content: .object([:])),
    nil, .emptyObject, 1),
  DecodeCase(
    "\nb {\n}\n", .blockAttributes("b", as: .string), nil,
    .emptyMap(of: .string), 0),
  DecodeCase(
    "\nb {\n  hello = \"world\"\n}\n",
    .blockAttributes("b", as: .string),
    nil, .map(["hello": .string("world")]), 0),
  DecodeCase(
    "\nb {\n  hello = true\n}\n",
    .blockAttributes("b", as: .string), nil,
    .map(["hello": .string("true")]), 0),
  DecodeCase(
    "\nb {\n  hello   = true\n  goodbye = 5\n}\n",
    .blockAttributes("b", as: .string), nil,
    .map(["hello": .string("true"), "goodbye": .string("5")]), 0),
  DecodeCase(
    "", .blockAttributes("b", as: .string), nil,
    .null(.map(.string)), 0),
  // missing b block
  DecodeCase(
    "", .blockAttributes("b", as: .string, isRequired: true), nil,
    .null(.map(.string)), 1),
  DecodeCase(
    "",
    .blockAttributes("b", as: .object(["attr": .string], optional: ["attr"])),
    nil, .null(.map(.object(["attr": .string]))), 0),
  // duplicate b block
  DecodeCase(
    "\nb {\n}\nb {\n}\n\t\t\t", .blockAttributes("b", as: .string),
    nil,
    .emptyMap(of: .string), 1),
  // duplicate b block
  DecodeCase(
    "\nb {\n}\nb {\n}\n\t\t\t",
    .blockAttributes("b", as: .string, isRequired: true), nil,
    .emptyMap(of: .string), 1),
  DecodeCase(
    "\nb {}\nb {}\n", .blockList("b", content: .object([:])), nil,
    .list([.emptyObject, .emptyObject]), 0),
  DecodeCase(
    "", .blockList("b", content: .object([:])), nil,
    .emptyList(of: .emptyObject), 0),
  DecodeCase(
    "\nb \"foo\" {}\nb \"bar\" {}\n",
    .blockList("b", content: .label(0, named: "name")),
    nil, .list([.string("foo"), .string("bar")]), 0),
  // too many b blocks
  DecodeCase(
    "\nb {}\nb {}\nb {}\n",
    .blockList("b", count: ...2, content: .object([:])), nil,
    .list([.emptyObject, .emptyObject, .emptyObject]), 1),
  // insufficient b blocks
  DecodeCase(
    "\nb {}\nb {}\n",
    .blockList("b", count: 10..., content: .object([:])), nil,
    .list([.emptyObject, .emptyObject]), 1),
  // Unconsistent argument types in b blocks
  DecodeCase(
    "\nb {\n\ta = true\n}\nb {\n\ta = 1\n}\n",
    .blockList("b", content: .attribute("a", as: .dynamic)),
    nil, .dynamic, 1),
  DecodeCase(
    "\nb {\n\ta = true\n}\nb {\n\ta = \"not a bool\"\n}\n",
    .blockList("b", content: .attribute("a", as: .dynamic)),
    // type unification generalizes all the values to strings
    nil, .list([.string("true"), .string("not a bool")]), 0),
  DecodeCase(
    "\nb {}\nb {}\n",
    .blockSet("b", count: ...2, content: .object([:])), nil,
    .set([.emptyObject, .emptyObject]), 0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"baz\" {}\n",
    .blockSet(
      "b",
      content: .tuple([
        .label(1, named: "name"),
        .label(0, named: "type"),
      ])),
    nil,
    .set([
      .tuple([.string("bar"), .string("foo")]),
      .tuple([.string("baz"), .string("bar")]),
    ]), 0),
  // Unconsistent argument types in b blocks
  DecodeCase(
    "\nb {\n\ta = true\n}\nb {\n\ta = 1\n}\n",
    .blockSet("b", content: .attribute("a", as: .dynamic)),
    nil, .dynamic, 1),
  DecodeCase(
    "\nb {\n\ta = true\n}\nb {\n\ta = \"not a bool\"\n}\n",
    .blockSet("b", content: .attribute("a", as: .dynamic)),
    // type unification generalizes all the values to strings
    nil, .set([.string("true"), .string("not a bool")]), 0),
  DecodeCase(
    "\nb \"foo\" {}\nb \"bar\" {}\n",
    .blockMap("b", labels: ["key"], content: .object([:])), nil,
    .map(["foo": .emptyObject, "bar": .emptyObject]), 0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"baz\" {}\n",
    .blockMap("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .map(["foo": .map(["bar": .emptyObject]), "bar": .map(["baz": .emptyObject])]), 0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"bar\" {}\n",
    .blockMap("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .map(["foo": .map(["bar": .emptyObject]), "bar": .map(["bar": .emptyObject])]), 0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"foo\" \"baz\" {}\n",
    .blockMap("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .map(["foo": .map(["bar": .emptyObject, "baz": .emptyObject])]), 0),
  // too many labels
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\n",
    .blockMap("b", labels: ["key"], content: .object([:])), nil,
    .emptyMap(of: .emptyObject), 1),
  // not enough labels
  DecodeCase(
    "\nb \"bar\" {}\n",
    .blockMap("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .emptyMap(of: .emptyObject), 1),
  // duplicate b block
  DecodeCase(
    "\nb \"foo\" {}\nb \"foo\" {}\n",
    .blockMap("b", labels: ["key"], content: .object([:])), nil,
    .map(["foo": .emptyObject]), 1),
  // duplicate b block
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"foo\" \"bar\" {}\n",
    .blockMap("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .map(["foo": .map(["bar": .emptyObject])]), 1),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"baz\" {}\n",
    .blockMap("b", labels: ["type"], content: .label(0, named: "name")),
    nil, .map(["foo": .string("bar"), "bar": .string("baz")]), 0),
  // missing name
  DecodeCase(
    "\nb \"foo\" {}\n",
    .blockMap("b", labels: ["type"], content: .label(0, named: "name")),
    nil, .emptyMap(of: .string), 1),
  DecodeCase(
    "\nb {}\nb {}\n", .blockTuple("b", content: .object([:])), nil,
    .tuple([.emptyObject, .emptyObject]), 0),
  DecodeCase(
    "", .blockTuple("b", content: .object([:])), nil, .emptyTuple, 0
  ),
  DecodeCase(
    "\nb \"foo\" {}\nb \"bar\" {}\n",
    .blockTuple("b", content: .label(0, named: "name")),
    nil, .tuple([.string("foo"), .string("bar")]), 0),
  // too many b blocks
  DecodeCase(
    "\nb {}\nb {}\nb {}\n",
    .blockTuple("b", count: ...2, content: .object([:])), nil,
    .tuple([.emptyObject, .emptyObject, .emptyObject]), 1),
  // insufficient b blocks
  DecodeCase(
    "\nb {}\nb {}\n",
    .blockTuple("b", count: 10..., content: .object([:])), nil,
    .tuple([.emptyObject, .emptyObject]), 1),
  DecodeCase(
    "\nb {\n\ta = true\n}\nb {\n\ta = 1\n}\n",
    .blockTuple("b", content: .attribute("a", as: .dynamic)),
    nil, .tuple([.true, .number(1)]), 0),
  DecodeCase(
    "\nb {\n\ta = true\n}\nb {\n\ta = \"not a bool\"\n}\n",
    .blockTuple("b", content: .attribute("a", as: .dynamic)),
    nil, .tuple([.true, .string("not a bool")]), 0),
  DecodeCase(
    "\nb \"foo\" {}\nb \"bar\" {}\n",
    .blockObject("b", labels: ["key"], content: .object([:])),
    nil,
    .object(["foo": .emptyObject, "bar": .emptyObject]), 0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"baz\" {}\n",
    .blockObject("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .object(["foo": .object(["bar": .emptyObject]), "bar": .object(["baz": .emptyObject])]),
    0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"bar\" {}\n",
    .blockObject("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .object(["foo": .object(["bar": .emptyObject]), "bar": .object(["bar": .emptyObject])]),
    0),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"foo\" \"baz\" {}\n",
    .blockObject("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .object(["foo": .object(["bar": .emptyObject, "baz": .emptyObject])]), 0),
  // too many labels
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\n",
    .blockObject("b", labels: ["key"], content: .object([:])),
    nil,
    .emptyObject, 1),
  // not enough labels
  DecodeCase(
    "\nb \"bar\" {}\n",
    .blockObject("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .emptyObject, 1),
  // duplicate b block
  DecodeCase(
    "\nb \"foo\" {}\nb \"foo\" {}\n",
    .blockObject("b", labels: ["key"], content: .object([:])),
    nil,
    .object(["foo": .emptyObject]), 1),
  // duplicate b block
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"foo\" \"bar\" {}\n",
    .blockObject("b", labels: ["key1", "key2"], content: .object([:])),
    nil, .object(["foo": .object(["bar": .emptyObject])]), 1),
  DecodeCase(
    "\nb \"foo\" \"bar\" {}\nb \"bar\" \"baz\" {}\n",
    .blockObject("b", labels: ["type"], content: .label(0, named: "name")),
    nil, .object(["foo": .string("bar"), "bar": .string("baz")]), 0),
  // missing name
  DecodeCase(
    "\nb \"foo\" {}\n",
    .blockObject("b", labels: ["type"], content: .label(0, named: "name")),
    nil, .emptyObject, 1),
  DecodeCase(
    "\nb \"foo\" {\n\targ = true\n}\nb \"bar\" {\n\targ = 1\n}\n",
    .blockObject("b", labels: ["type"], content: .attribute("arg", as: .dynamic)),
    nil, .object(["foo": .true, "bar": .number(1)]), 0),
]

@Test("TestDecode", arguments: decodeCases.enumerated().map { ($0.offset, $0.element) })
private func decode(_ index: Int, _ test: DecodeCase) {
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
    Array(test.config.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  let (got, valueDiagnostics) = test.spec.decode(file.body, in: test.context)
    .pair

  let diagnostics = parseDiagnostics + valueDiagnostics
  #expect(
    diagnostics.count == test.diagnosticCount,
    "\(diagnostics.map(\.description).joined(separator: "\n"))")
  #expect(got == test.want, "got: \(got.debugDescription)")
}

private let sourceRangeCases: [(String, HCLSpec, HCLRange)] = [
  (
    "a = 1\n", .attribute("a", as: .dynamic),
    HCLRange(
      start: HCLPosition(line: 1, column: 5, byte: 4), end: HCLPosition(line: 1, column: 6, byte: 5)
    )
  ),
  (
    "\nb {\n  a = 1\n}\n",
    .block("b", content: .attribute("a", as: .dynamic)),
    HCLRange(
      start: HCLPosition(line: 3, column: 7, byte: 11),
      end: HCLPosition(line: 3, column: 8, byte: 12))
  ),
  (
    "\nb {\n  c {\n    a = 1\n  }\n}\n",
    .block("b", content: .block("c", content: .attribute("a", as: .dynamic))),
    HCLRange(
      start: HCLPosition(line: 4, column: 9, byte: 19),
      end: HCLPosition(line: 4, column: 10, byte: 20))
  ),
]

@Test(
  "TestSourceRange",
  arguments: sourceRangeCases.enumerated().map {
    ($0.offset, $0.element.0, $0.element.1, $0.element.2)
  })
private func sourceRange(
  _ index: Int, _ config: String, _ spec: HCLSpec, _ want: HCLRange
) {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(
    Array(config.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(diagnostics.isEmpty)
  #expect(spec.sourceRange(in: file.body) == want)
}
