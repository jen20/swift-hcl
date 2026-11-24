/// How serious the problem of a diagnostic is.
public enum HCLDiagnosticSeverity: Hashable, Sendable {
  /// A problem that stops parsing or evaluation of the subject.
  case error

  /// A problem that needs attention but does not stop progress, such as a
  /// deprecation.
  case warning
}

/// A diagnostic: an error or a warning about configuration, with a summary,
/// a detail and source ranges.
public struct HCLDiagnostic: Error, Sendable, CustomStringConvertible {
  /// How serious the problem is.
  public var severity: HCLDiagnosticSeverity

  /// A short English description of the problem.
  public var summary: String

  /// A longer English description of the problem and of how to solve it.
  public var detail: String

  /// The source range of exactly the construct with the problem, if any.
  public var subject: HCLRange?

  /// A wider source range around ``subject`` to show with it, if any. If it
  /// is set, ``subject`` is set too.
  public var context: HCLRange?

  /// The expression whose evaluation had the problem, if any.
  public var expression: (any HCLExpression)?

  /// The evaluation context of the evaluation that had the problem, if any.
  public var evaluationContext: HCLEvaluationContext?

  /// Details of the problem for a program to read, if any. Read them with
  /// ``extra(as:)``, which also finds details that other details wrap.
  public var extra: (any HCLDiagnosticExtra)?

  /// Creates a diagnostic.
  ///
  /// - Parameters:
  ///   - severity: Whether it is an error or a warning.
  ///   - summary: A short text that names the problem.
  ///   - detail: Sentences that explain the problem, and how to correct it.
  ///   - subject: The source range that the problem is about.
  ///   - context: A larger range around the subject, which the diagnostic
  ///     writer also shows.
  ///   - expression: The expression whose evaluation gave the problem.
  ///   - evaluationContext: The context of that evaluation. The diagnostic
  ///     writer shows the values of the variables that the expression uses.
  ///   - extra: More information for programs. Read it with
  ///     ``HCLDiagnostic/extra(as:)``.
  public init(
    severity: HCLDiagnosticSeverity,
    summary: String,
    detail: String = "",
    subject: HCLRange? = nil,
    context: HCLRange? = nil,
    expression: (any HCLExpression)? = nil,
    evaluationContext: HCLEvaluationContext? = nil,
    extra: (any HCLDiagnosticExtra)? = nil
  ) {
    self.severity = severity
    self.summary = summary
    self.detail = detail
    self.subject = subject
    self.context = context
    self.expression = expression
    self.evaluationContext = evaluationContext
    self.extra = extra
  }

  /// An error about the subject.
  ///
  /// ```swift
  /// diagnostics.append(
  ///   .error("Invalid port", detail: "A port is a number.", subject: attribute.range))
  /// ```
  ///
  /// - Parameters:
  ///   - summary: A short text that names the problem.
  ///   - detail: Sentences that explain the problem, and how to correct it.
  ///   - subject: The source range that the problem is about.
  ///   - context: A larger range around the subject, which the diagnostic
  ///     writer also shows.
  ///   - expression: The expression whose evaluation gave the problem.
  ///   - evaluationContext: The context of that evaluation. The diagnostic
  ///     writer shows the values of the variables that the expression uses.
  ///   - extra: More information for programs. Read it with
  ///     ``HCLDiagnostic/extra(as:)``.
  public static func error(
    _ summary: String,
    detail: String = "",
    subject: HCLRange? = nil,
    context: HCLRange? = nil,
    expression: (any HCLExpression)? = nil,
    evaluationContext: HCLEvaluationContext? = nil,
    extra: (any HCLDiagnosticExtra)? = nil
  ) -> HCLDiagnostic {
    HCLDiagnostic(
      severity: .error, summary: summary, detail: detail, subject: subject, context: context,
      expression: expression, evaluationContext: evaluationContext, extra: extra)
  }

  /// A warning about the subject.
  ///
  /// - Parameters:
  ///   - summary: A short text that names the problem.
  ///   - detail: Sentences that explain the problem, and how to correct it.
  ///   - subject: The source range that the problem is about.
  ///   - context: A larger range around the subject, which the diagnostic
  ///     writer also shows.
  ///   - expression: The expression whose evaluation gave the problem.
  ///   - evaluationContext: The context of that evaluation. The diagnostic
  ///     writer shows the values of the variables that the expression uses.
  ///   - extra: More information for programs. Read it with
  ///     ``HCLDiagnostic/extra(as:)``.
  public static func warning(
    _ summary: String,
    detail: String = "",
    subject: HCLRange? = nil,
    context: HCLRange? = nil,
    expression: (any HCLExpression)? = nil,
    evaluationContext: HCLEvaluationContext? = nil,
    extra: (any HCLDiagnosticExtra)? = nil
  ) -> HCLDiagnostic {
    HCLDiagnostic(
      severity: .warning, summary: summary, detail: detail, subject: subject, context: context,
      expression: expression, evaluationContext: evaluationContext, extra: extra)
  }

  /// A short text of the diagnostic: the subject, the summary and the
  /// detail. It leaves out a part that the diagnostic does not have.
  public var description: String {
    let location = subject.map { "\($0): " } ?? ""
    return location + summary + (detail.isEmpty ? "" : "; " + detail)
  }
}

/// A list of diagnostics, which is also an error.
public struct HCLDiagnostics: Error, Sendable, CustomStringConvertible,
  RandomAccessCollection, MutableCollection, RangeReplaceableCollection, ExpressibleByArrayLiteral
{
  private var storage: [HCLDiagnostic]

  /// No diagnostics.
  public init() {
    storage = []
  }

  /// The given diagnostics.
  public init(_ diagnostics: some Sequence<HCLDiagnostic>) {
    storage = Array(diagnostics)
  }

  /// The given diagnostics.
  public init(arrayLiteral diagnostics: HCLDiagnostic...) {
    storage = diagnostics
  }

  /// The index of the first diagnostic.
  public var startIndex: Int { storage.startIndex }

  /// The index after the last diagnostic.
  public var endIndex: Int { storage.endIndex }

  /// The diagnostic at the index.
  public subscript(position: Int) -> HCLDiagnostic {
    get { storage[position] }
    set { storage[position] = newValue }
  }

  /// Replaces a range of the diagnostics.
  public mutating func replaceSubrange(
    _ subrange: Range<Int>, with newElements: some Collection<HCLDiagnostic>
  ) {
    storage.replaceSubrange(subrange, with: newElements)
  }

  /// Whether any diagnostic is an error.
  public var hasErrors: Bool {
    storage.contains { $0.severity == .error }
  }

  /// The diagnostics that are errors.
  public var errors: [HCLDiagnostic] {
    storage.filter { $0.severity == .error }
  }

  /// A short text of the diagnostics: the first one and the number of the
  /// others.
  public var description: String {
    switch storage.count {
    case 0: "no diagnostics"
    case 1: storage[0].description
    default: "\(storage[0].description), and \(storage.count - 1) other diagnostic(s)"
    }
  }
}

/// Details of a diagnostic for a program to read, such as
/// ``HCLSyntax/FunctionCallFailure``.
///
/// An application can define its own details, and put them in the
/// diagnostics that it makes.
public protocol HCLDiagnosticExtra: Sendable {
  /// Other details that these details wrap, or `nil`, which is the default.
  /// They must never lead back to details that wrap them.
  var wrappedExtra: (any HCLDiagnosticExtra)? { get }
}

extension HCLDiagnosticExtra {
  public var wrappedExtra: (any HCLDiagnosticExtra)? { nil }
}

extension HCLDiagnostic {
  /// The details of the given type: the ``extra`` value itself, or a value
  /// that it wraps, directly or through other wrappers. It is `nil` if there
  /// is no such value.
  ///
  /// ```swift
  /// if let unknown = diagnostic.extra(as: HCLSyntax.UnknownFunction.self) {
  ///   print("no function has the name", unknown.name)
  /// }
  /// ```
  ///
  /// The type can be a protocol, so that code that makes diagnostics can
  /// give different values for the same purpose.
  public func extra<T>(as type: T.Type) -> T? {
    var extra = self.extra
    while let current = extra {
      if let found = current as? T {
        return found
      }
      extra = current.wrappedExtra
    }
    return nil
  }
}
