import HCL

extension HCLSpecsuite {
  /// The first expected traversal that is equivalent to the one found.
  static func findTraversalSpec(
    _ got: HCLTraversal, _ candidates: [TestFile.ExpectTraversal]
  ) -> TestFile.ExpectTraversal? {
    candidates.first { traversalsAreEquivalent($0.traversal, got) }
  }

  /// The first found traversal that is equivalent to the expected one.
  static func findTraversalForSpec(
    _ want: TestFile.ExpectTraversal, _ have: [HCLTraversal]
  ) -> HCLTraversal? {
    have.first { traversalsAreEquivalent($0, want.traversal) }
  }

  /// Whether the traversals have the same steps, ignoring source ranges.
  static func traversalsAreEquivalent(_ a: HCLTraversal, _ b: HCLTraversal) -> Bool {
    guard a.rootName == b.rootName, a.path.count == b.path.count else { return false }
    for (aStep, bStep) in zip(a.path, b.path) {
      switch (aStep, bStep) {
      case (.attribute(let aName, _), .attribute(let bName, _)):
        if aName != bName { return false }
      case (.index(let aKey, _), .index(let bKey, _)):
        // cty RawEquals.
        if aKey != bKey { return false }
      default:
        return false
      }
    }
    return true
  }

  /// Checks that a found traversal has the expected filename and range.
  /// The expectation must be the one that findTraversalSpec gave for it.
  static func checkTraversalsMatch(
    _ got: HCLTraversal, filename: String, _ match: TestFile.ExpectTraversal
  ) -> HCLDiagnostics {
    var diagnostics: HCLDiagnostics = []

    let gotRange = got.sourceRange
    let matchRange = match.range

    if gotRange.filename != filename {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Incorrect filename in detected traversal",
          detail:
            "Filename was reported as \"\(gotRange.filename)\", but was expecting \"\(filename)\".",
          subject: match.traversal.sourceRange))
      return diagnostics
    }

    // The filename is right, so the expected range gets it too, to point
    // at the right place in the other diagnostics.
    let wantRange = HCLRange(filename: filename, start: matchRange.start, end: matchRange.end)

    if gotRange.start != wantRange.start {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Incorrect start position in detected traversal",
          detail: positionMismatch("Start", got: gotRange.start, want: wantRange.start),
          subject: wantRange))
    }
    if gotRange.end != wantRange.end {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Incorrect end position in detected traversal",
          detail: positionMismatch("End", got: gotRange.end, want: wantRange.end),
          subject: wantRange))
    }
    return diagnostics
  }

  private static func positionMismatch(_ which: String, got: HCLPosition, want: HCLPosition)
    -> String
  {
    "\(which) position was reported as line \(got.line) column \(got.column) byte \(got.byte),"
      + " but was expecting line \(want.line) column \(want.column) byte \(want.byte)."
  }
}
