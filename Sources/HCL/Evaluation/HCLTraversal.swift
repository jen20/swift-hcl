import Cty

/// A path from a variable to a value, such as `var.region` or
/// `local.list[0]`.
///
/// It is the name of a variable, which an evaluation context has, and a
/// relative path from the value of the variable:
///
/// ```swift
/// let region = HCLTraversal("var", path: [.attribute("region")])
/// let value = try region.evaluate(in: context).get()
/// ```
///
/// A traversal with a ``HCLTraversalStep/splat(range:)`` step is a pattern.
/// It cannot be evaluated, but static analysis can use it. Only functions
/// that say so make patterns.
public struct HCLTraversal: Hashable, Sendable {
  /// The name of the variable.
  public var rootName: String

  /// The source range of the name of the variable.
  public var rootRange: HCLRange

  /// The path from the value of the variable.
  public var path: HCLRelativeTraversal

  /// A traversal from the name of a variable and the path from its value.
  public init(
    _ rootName: String, range: HCLRange = .unknown, path: HCLRelativeTraversal = []
  ) {
    self.rootName = rootName
    self.rootRange = range
    self.path = path
  }

  /// The traversal with more steps at the end.
  public func appending(contentsOf steps: some Sequence<HCLTraversalStep>) -> HCLTraversal {
    var result = self
    result.path.append(contentsOf: steps)
    return result
  }

  /// Whether the traversal is a pattern: whether it has a splat step.
  public var isPattern: Bool { path.isPattern }

  /// The range from the start of the name of the variable to the end of the
  /// last step.
  public var sourceRange: HCLRange {
    guard let last = path.last else { return rootRange }
    return rootRange.extended(to: last.sourceRange)
  }

  /// The value at the traversal in the evaluation context. The variable is
  /// looked up in the context and then in its parents. After an error it is
  /// `CtyValue.dynamic`.
  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    var current = context
    var hasVariables = false
    while let this = current {
      if let variables = this.variables {
        hasVariables = true
        if let value = variables[rootName] {
          return path.evaluate(from: value)
        }
      }
      current = this.parent
    }

    if !hasVariables {
      return HCLResult(
        .dynamic,
        diagnostics: [
          .error(
            "Variables not allowed",
            detail: "Variables may not be used here.",
            subject: rootRange
          )
        ])
    }

    // The names of each context come in sorted order, so the suggestion is
    // the same on each run when two names are close.
    var suggestions: [String] = []
    current = context
    while let this = current {
      suggestions.append(contentsOf: (this.variables ?? [:]).keys.sorted())
      current = this.parent
    }
    let suggestion = didYouMean(rootName, in: suggestions) ?? ""

    return HCLResult(
      .dynamic,
      diagnostics: [
        .error(
          "Unknown variable",
          detail: "There is no variable named \(quoteString(rootName)).\(suggestion)",
          subject: rootRange
        )
      ])
  }
}

/// A path of steps through a value, such as attribute and index lookups.
///
/// It is the part of an ``HCLTraversal`` after the name of the variable.
public struct HCLRelativeTraversal: Hashable, Sendable, RandomAccessCollection,
  MutableCollection, RangeReplaceableCollection, ExpressibleByArrayLiteral
{
  private var steps: [HCLTraversalStep]

  /// A path with no steps.
  public init() {
    steps = []
  }

  /// A path with the given steps.
  public init(_ steps: some Sequence<HCLTraversalStep>) {
    self.steps = Array(steps)
  }

  /// A path with the given steps.
  public init(arrayLiteral steps: HCLTraversalStep...) {
    self.steps = steps
  }

  /// The index of the first step.
  public var startIndex: Int { steps.startIndex }

  /// The index after the last step.
  public var endIndex: Int { steps.endIndex }

  /// The step at the index.
  public subscript(position: Int) -> HCLTraversalStep {
    get { steps[position] }
    set { steps[position] = newValue }
  }

  /// Replaces a range of the steps.
  public mutating func replaceSubrange(
    _ subrange: Range<Int>, with newElements: some Collection<HCLTraversalStep>
  ) {
    steps.replaceSubrange(subrange, with: newElements)
  }

  /// Whether the path has a splat step.
  public var isPattern: Bool {
    steps.contains { step in
      if case .splat = step { return true }
      return false
    }
  }

  /// The range from the start of the first step to the end of the last step.
  /// It is unknown for a path with no steps.
  public var sourceRange: HCLRange {
    guard let first = steps.first, let last = steps.last else { return .unknown }
    return first.sourceRange.extended(to: last.sourceRange)
  }

  /// The value at the end of the path from a value. After an error it is
  /// `CtyValue.dynamic`.
  public func evaluate(from value: CtyValue) -> HCLResult<CtyValue> {
    var current = value
    var diagnostics = HCLDiagnostics()
    for step in steps {
      let (next, stepDiagnostics) = step.evaluate(from: current).pair
      current = next
      diagnostics.append(contentsOf: stepDiagnostics)
      if stepDiagnostics.hasErrors {
        return HCLResult(.dynamic, diagnostics: diagnostics)
      }
    }
    return HCLResult(current, diagnostics: diagnostics)
  }
}

/// A step of a path through a value.
public enum HCLTraversalStep: Hashable, Sendable {
  /// A lookup of an attribute by name.
  case attribute(String, range: HCLRange = .unknown)

  /// The index operation with a key.
  case index(CtyValue, range: HCLRange = .unknown)

  /// A wildcard for any index, in a pattern. It cannot be evaluated.
  case splat(range: HCLRange = .unknown)

  /// The result of the step from the value.
  public func evaluate(from value: CtyValue) -> HCLResult<CtyValue> {
    switch self {
    case .attribute(let name, let range):
      return value.attribute(named: name, range: range)
    case .index(let key, let range):
      return value.element(at: key, range: range)
    case .splat(let range):
      return HCLResult(
        .dynamic,
        diagnostics: [
          .error(
            "Cannot evaluate traversal pattern",
            detail:
              "This is a pattern for matching against traversals rather than a concrete traversal, so it cannot be directly evaluated.",
            subject: range
          )
        ])
    }
  }

  /// The source range of the step.
  public var sourceRange: HCLRange {
    switch self {
    case .attribute(_, let range), .index(_, let range), .splat(let range):
      range
    }
  }
}
