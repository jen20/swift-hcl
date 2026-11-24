import Cty
import HCL
import Testing

private let parseTraversalCases: [(source: String, diagnosticCount: Int, want: HCLTraversal?)] = [
  (
    "", 1,
    nil
  ),
  (
    "foo", 0,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
  (
    "foo.bar.baz", 0,
    HCLTraversal(
      "foo", range: rg(0, 1, 1, 3, 1, 4),
      path: [
        .attribute("bar", range: rg(3, 1, 4, 7, 1, 8)),
        .attribute("baz", range: rg(7, 1, 8, 11, 1, 12)),
      ])
  ),
  (
    "foo[1]", 0,
    HCLTraversal(
      "foo", range: rg(0, 1, 1, 3, 1, 4), path: [.index(.number(1), range: rg(3, 1, 4, 6, 1, 7))])
  ),
  (
    "foo[1][2]", 0,
    HCLTraversal(
      "foo", range: rg(0, 1, 1, 3, 1, 4),
      path: [
        .index(.number(1), range: rg(3, 1, 4, 6, 1, 7)),
        .index(.number(2), range: rg(6, 1, 7, 9, 1, 10)),
      ])
  ),
  (
    "foo[1].bar", 0,
    HCLTraversal(
      "foo", range: rg(0, 1, 1, 3, 1, 4),
      path: [
        .index(.number(1), range: rg(3, 1, 4, 6, 1, 7)),
        .attribute("bar", range: rg(6, 1, 7, 10, 1, 11)),
      ])
  ),
  (
    "foo.", 1,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
  (
    "foo[", 1,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
  (
    "foo[index]", 1,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
  (
    "foo[0", 1,
    HCLTraversal(
      "foo", range: rg(0, 1, 1, 3, 1, 4), path: [.index(.number(0), range: rg(3, 1, 4, 5, 1, 6))])
  ),
  (
    "foo 0", 1,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
  (
    "foo[*]", 0,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4), path: [.splat(range: rg(3, 1, 4, 6, 1, 7))])
  ),
  (
    "foo.*", 1,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
  (
    "foo[*].bar", 1,
    HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4))
  ),
]

@Suite struct HCLSyntaxParseTraversalTests {
  @Test("TestParseTraversalAbs", arguments: parseTraversalCases)
  func parseTraversalAbs(_ test: (source: String, diagnosticCount: Int, want: HCLTraversal?)) {
    // The splat case is skipped: only the pattern parser allows splats.
    if test.source != "foo[*]" {
      do {
        let (got, diagnostics) = HCLSyntax.parseAbsoluteTraversal(
          Array(test.source.utf8), filename: "", start: .initial
        ).pair
        #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
        #expect(got == test.want)
      }
    }

    // This case is skipped, because it tests that the other parser fails.
    if test.source != "foo[*].bar" {
      do {
        let (got, diagnostics) = HCLSyntax.parseAbsoluteTraversalPattern(
          Array(test.source.utf8), filename: "", start: .initial
        ).pair
        #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
        #expect(got == test.want)
      }
    }
  }

  // The diagnostics of traversal parsing.
  @Test func traversalDiagnostics() throws {
    func details(_ source: String) -> [String] {
      HCLSyntax.parseAbsoluteTraversalPattern(Array(source.utf8), filename: "").diagnostics.map(
        \.detail)
    }
    #expect(details("1") == ["Must begin with a variable name."])
    #expect(details("a.*") == ["Splat expressions (.*) may not be used here."])
    #expect(details("a.[") == ["Dot must be followed by attribute name."])
    #expect(details("a[\"b\"") == ["Index key must be followed by a closing bracket."])
    #expect(details("a[*") == ["Index key must be followed by a closing bracket."])
    #expect(
      details("a[b]") == [
        "Index brackets must contain either a literal number or a literal string."
      ])
    #expect(details("a+") == ["Expected an attribute access or an index operator."])
    #expect(
      HCLSyntax.parseAbsoluteTraversal(Array("a[*]".utf8), filename: "").diagnostics.map(\.detail)
        == ["Splat expressions ([*]) may not be used here."])

    let (traversal, diagnostics) = HCLSyntax.parseAbsoluteTraversal(
      Array("a[\"b\"][1.5]".utf8), filename: ""
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(
      traversal
        == HCLTraversal(
          "a", range: at(0, 1),
          path: [
            .index("b", range: at(1, 6)),
            .index(try .number(parsing: "1.5"), range: at(6, 11)),
          ]))
  }
}

private func at(_ start: Int, _ end: Int) -> HCLRange {
  HCLRange(
    start: HCLPosition(line: 1, column: start + 1, byte: start),
    end: HCLPosition(line: 1, column: end + 1, byte: end))
}
