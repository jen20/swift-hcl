// Each case is named by its two-digit index. Where the type of an AttributeSpec
// does not matter, it is the dynamic pseudo-type.

import Cty
import HCL
import Testing

/// A traversal of one root name, with its range in a file with no name.
private func root(_ name: String, _ start: (Int, Int, Int), _ end: (Int, Int, Int))
  -> HCLTraversal
{
  HCLTraversal(
    name,
    range: HCLRange(
      start: HCLPosition(line: start.0, column: start.1, byte: start.2),
      end: HCLPosition(line: end.0, column: end.1, byte: end.2)))
}

private func attr(_ name: String) -> HCLSpec {
  HCLSpec.attribute(name, as: .dynamic)
}

private let variablesCases: [(String, HCLSpec, [HCLTraversal])] = [
  ("", .object([:]), []),
  ("a = foo\n", .object([:]), []),  // "a" is not actually used, so "foo" is not required
  ("a = foo\n", attr("a"), [root("foo", (1, 5, 4), (1, 8, 7))]),
  (
    "a = foo\nb = bar\n", attr("a").defaulting(to: attr("b")),
    [root("foo", (1, 5, 4), (1, 8, 7)), root("bar", (2, 5, 12), (2, 8, 15))]
  ),
  ("a = foo\n", ["a": attr("a")], [root("foo", (1, 5, 4), (1, 8, 7))]),
  (
    "\nb {\n  a = foo\n}\n", .block("b", content: attr("a")),
    [root("foo", (3, 7, 11), (3, 10, 14))]
  ),
  (
    "\nb {\n  a = foo\n  b = bar\n}\n",
    .blockAttributes("b", as: .string),
    [root("foo", (3, 7, 11), (3, 10, 14)), root("bar", (4, 7, 21), (4, 10, 24))]
  ),
  (
    "\nb {\n  a = foo\n}\nb {\n  a = bar\n}\nc {\n  a = baz\n}\n",
    .blockList("b", content: attr("a")),
    [root("foo", (3, 7, 11), (3, 10, 14)), root("bar", (6, 7, 27), (6, 10, 30))]
  ),
]

@Test(
  "TestVariables",
  arguments: variablesCases.enumerated().map {
    ($0.offset, $0.element.0, $0.element.1, $0.element.2)
  })
private func variables(
  _ index: Int, _ config: String, _ spec: HCLSpec, _ want: [HCLTraversal]
) {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(
    Array(config.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(diagnostics.isEmpty)
  #expect(spec.variables(in: file.body) == want)
}
