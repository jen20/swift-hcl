// Tests of traversals, evaluation contexts, diagnostics and name
// suggestions. The expected texts are those of Go HCL.

import Cty
import HCL
import Testing

private func at(_ byte: Int) -> HCLRange {
  HCLRange(
    filename: "t.hcl",
    start: HCLPosition(line: 1, column: byte + 1, byte: byte),
    end: HCLPosition(line: 1, column: byte + 2, byte: byte + 1))
}

@Suite struct TraversalTests {
  let traversal: HCLTraversal = HCLTraversal(
    "var", range: at(0), path: [.attribute("list", range: at(3)), .index(.number(1), range: at(8))])

  @Test func traversesFromAContextAndItsParents() throws {
    let parent = try HCLEvaluationContext(variables: [
      "var": .object(["list": .list([.string("a"), .string("b")])])
    ])
    let child = parent.makeChild(variables: ["other": .true])
    #expect(child.parent?.variables?["var"] != nil)
    #expect(parent.parent == nil)

    let (value, diagnostics) = traversal.evaluate(in: child).pair
    #expect(diagnostics.isEmpty)
    #expect(value == .string("b"))

    #expect(traversal.path.evaluate(from: parent.variables!["var"]!).value == .string("b"))
  }

  @Test func variablesNotAllowed() {
    for context in [nil, HCLEvaluationContext(), HCLEvaluationContext().makeChild()] {
      let (value, diagnostics) = traversal.evaluate(in: context).pair
      #expect(value == .dynamic)
      #expect(diagnostics.count == 1)
      #expect(diagnostics.first?.summary == "Variables not allowed")
      #expect(diagnostics.first?.detail == "Variables may not be used here.")
      #expect(diagnostics.first?.subject == at(0))
    }
  }

  @Test func unknownVariableWithSuggestion() {
    let context = HCLEvaluationContext(variables: ["vars": .true]).makeChild(variables: [
      "local": .true
    ])
    let (_, diagnostics) = traversal.evaluate(in: context).pair
    #expect(diagnostics.first?.summary == "Unknown variable")
    #expect(diagnostics.first?.detail == #"There is no variable named "var". Did you mean "vars"?"#)

    let (_, far) = HCLTraversal("something").evaluate(in: context).pair
    #expect(far.first?.detail == #"There is no variable named "something"."#)
  }

  @Test func relativeTraversalStopsAtTheFirstError() {
    let relative: HCLRelativeTraversal = [
      .attribute("missing", range: at(1)), .attribute("never"),
    ]
    let (value, diagnostics) = relative.evaluate(from: .object(["a": .true])).pair
    #expect(value == .dynamic)
    #expect(diagnostics.count == 1)
    #expect(
      diagnostics.first?.detail == #"This object does not have an attribute named "missing"."#)
    #expect(diagnostics.first?.subject == at(1))
  }

  @Test func patterns() {
    let pattern: HCLTraversal = HCLTraversal("a", path: [.splat(range: at(2)), .attribute("b")])
    #expect(pattern.isPattern)
    #expect(!traversal.isPattern)
    let (value, diagnostics) = pattern.evaluate(
      in:
        HCLEvaluationContext(variables: ["a": .true])
    ).pair
    #expect(value == .dynamic)
    #expect(diagnostics.first?.summary == "Cannot evaluate traversal pattern")
    #expect(
      diagnostics.first?.detail
        == "This is a pattern for matching against traversals rather than a concrete traversal, so it cannot be directly evaluated."
    )
  }

  @Test func shapeAndRanges() {
    #expect(traversal.rootName == "var")
    #expect(HCLRelativeTraversal().sourceRange.isUnknown)
    #expect(
      traversal.sourceRange
        == HCLRange(filename: "t.hcl", start: at(0).start, end: at(8).end))
    #expect(HCLTraversal("a", range: at(0)).sourceRange == at(0))
    let joined = HCLTraversal("a").appending(contentsOf: [.attribute("b")])
    #expect(joined == HCLTraversal("a", path: [.attribute("b")]))
  }
}

private protocol Hint: Sendable {
  var hint: String { get }
}

private struct HintExtra: Hint, HCLDiagnosticExtra {
  var hint: String
}

private struct Wrapper: HCLDiagnosticExtra {
  var wrappedExtra: (any HCLDiagnosticExtra)?
}

private struct NotAHint: HCLDiagnosticExtra {}

@Suite struct DiagnosticTests {
  let error = HCLDiagnostic(
    severity: .error, summary: "Bad", detail: "Very bad.", subject: HCLRange(filename: "a.hcl"))
  let warning = HCLDiagnostic(severity: .warning, summary: "Odd")

  @Test func descriptions() {
    #expect(error.description == "a.hcl: Bad; Very bad.")
    #expect(warning.description == "Odd")
    #expect(HCLDiagnostics().description == "no diagnostics")
    #expect(HCLDiagnostics([warning]).description == "Odd")
    #expect(
      HCLDiagnostics([error, warning, warning]).description
        == "a.hcl: Bad; Very bad., and 2 other diagnostic(s)")
  }

  @Test func errors() {
    var diagnostics: HCLDiagnostics = [warning]
    #expect(!diagnostics.hasErrors)
    #expect(diagnostics.errors.isEmpty)
    diagnostics.append(error)
    diagnostics.append(contentsOf: [warning])
    #expect(diagnostics.hasErrors)
    #expect(diagnostics.errors.map(\.summary) == ["Bad"])
    #expect(diagnostics.count == 3)
  }

  @Test func extras() {
    func withExtra(_ extra: any HCLDiagnosticExtra) -> HCLDiagnostic {
      HCLDiagnostic(severity: warning.severity, summary: warning.summary, extra: extra)
    }
    #expect(warning.extra(as: (any Hint).self) == nil)
    #expect(withExtra(HintExtra(hint: "direct")).extra(as: (any Hint).self)?.hint == "direct")
    let deep = withExtra(Wrapper(wrappedExtra: Wrapper(wrappedExtra: HintExtra(hint: "deep"))))
    #expect(deep.extra(as: (any Hint).self)?.hint == "deep")
    #expect(deep.extra(as: Wrapper.self) != nil)
    #expect(withExtra(Wrapper(wrappedExtra: nil)).extra(as: (any Hint).self) == nil)
    #expect(withExtra(NotAHint()).extra(as: (any Hint).self) == nil)
  }

  @Test func writesDiagnosticsInOrder() {
    let writer = HCLDiagnosticTextWriter(files: [:])
    #expect(
      writer.text(for: [warning, HCLDiagnostic(severity: .error, summary: "?")])
        == "Warning: Odd\n\nError: ?\n\n")
  }
}
