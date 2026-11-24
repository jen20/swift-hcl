// Static analysis reads the structure of an expression without evaluating
// it. The optional properties are requirements of HCLExpression, and this
// file has their defaults. The `require` methods give diagnostics.

/// A function call read from an expression without evaluation, by
/// ``HCLExpression/staticCall``.
public struct HCLStaticCall: Sendable {
  /// The function name.
  public var name: String

  /// The range of the function name.
  public var nameRange: HCLRange

  /// The argument expressions, in order.
  public var arguments: [any HCLExpression]

  /// The range from the opening parenthesis to the closing one.
  public var argumentsRange: HCLRange

  /// Creates a static call description.
  public init(
    name: String, nameRange: HCLRange = .unknown, arguments: [any HCLExpression] = [],
    argumentsRange: HCLRange = .unknown
  ) {
    self.name = name
    self.nameRange = nameRange
    self.arguments = arguments
    self.argumentsRange = argumentsRange
  }
}

/// The key expression and the value expression of one element of a map or
/// object construct.
public struct HCLKeyValuePair: Sendable {
  /// The key expression.
  public var key: any HCLExpression

  /// The value expression.
  public var value: any HCLExpression

  /// A pair from its key expression and its value expression.
  public init(key: any HCLExpression, value: any HCLExpression) {
    self.key = key
    self.value = value
  }
}

// MARK: - Defaults

// A wrapper has the structure of the expression that it wraps. Any other
// expression has no structure that can be read, unless its type says so.
extension HCLExpression {
  public var wrappedExpression: (any HCLExpression)? { nil }

  public var staticTraversal: HCLTraversal? { wrappedExpression?.staticTraversal }

  public var staticTraversalPattern: HCLTraversal? {
    if let wrappedExpression {
      return wrappedExpression.staticTraversalPattern
    }
    return staticTraversal
  }

  public var staticCall: HCLStaticCall? { wrappedExpression?.staticCall }

  public var staticElements: [any HCLExpression]? { wrappedExpression?.staticElements }

  public var staticPairs: [HCLKeyValuePair]? { wrappedExpression?.staticPairs }
}

extension HCLExpression {
  /// The physical expression in the source: the expression with each
  /// wrapper removed.
  ///
  /// A wrapper can change the value and the variables of an expression, so
  /// use this only for the static syntax of the configuration.
  public var unwrapped: any HCLExpression {
    var expression: any HCLExpression = self
    while let inner = expression.wrappedExpression {
      expression = inner
    }
    return expression
  }

  /// The expression as a static keyword, or `nil` if it is not one. A
  /// keyword is a single name, such as `foo` in `example = foo`.
  ///
  /// Use it where one of a fixed set of keywords is required and arbitrary
  /// expressions are not allowed:
  ///
  /// ```swift
  /// switch expression.staticKeyword {
  /// case "allow": ...
  /// case "deny": ...
  /// default: // an "invalid keyword" diagnostic
  /// }
  /// ```
  ///
  /// In the native syntax, the parser reads `true`, `false` and `null` as
  /// literal values. The native syntax expressions still give them as
  /// keywords.
  ///
  /// A keyword skips the normal evaluation of an expression, so use this
  /// only where a keyword changes the structure of the configuration.
  public var staticKeyword: String? {
    guard let traversal = staticTraversal, traversal.path.isEmpty else { return nil }
    return traversal.rootName
  }
}

// MARK: - Required structure

extension HCLExpression {
  /// The expression as an absolute traversal, such as `var.region`.
  ///
  /// Most callers want the value of an expression. Use this in the rare case
  /// that the caller needs the variable name and the steps after it, for
  /// example so that configuration can refer to a variable itself. Only
  /// attribute access and indexes with constant keys are allowed.
  ///
  /// - Throws: A diagnostic if ``staticTraversal`` is `nil`.
  public func requireStaticTraversal() throws(HCLDiagnostics) -> HCLTraversal {
    guard let traversal = staticTraversal else {
      throw structureDiagnostics(
        "A single static variable reference is required: only attribute access and indexing with constant keys. No calculations, function calls, template expressions, etc are allowed here.",
        range)
    }
    return traversal
  }

  /// The expression as a relative traversal.
  ///
  /// It accepts the expressions that ``requireStaticTraversal()`` accepts.
  /// The first step of the result is an attribute step with the name of the
  /// variable.
  ///
  /// - Throws: A diagnostic if ``staticTraversal`` is `nil`.
  public func requireStaticRelativeTraversal() throws(HCLDiagnostics) -> HCLRelativeTraversal {
    let traversal = try requireStaticTraversal()
    return [.attribute(traversal.rootName, range: traversal.rootRange)] + traversal.path
  }

  /// The expression as an absolute traversal pattern: a traversal that can
  /// also have wildcard steps, written with the splat syntax, such as
  /// `foo[*].bar`.
  ///
  /// A pattern cannot be evaluated to one value. It is for static analysis,
  /// such as to describe a set of traversals in a collection.
  ///
  /// - Throws: A diagnostic if ``staticTraversalPattern`` is `nil`.
  public func requireStaticTraversalPattern() throws(HCLDiagnostics) -> HCLTraversal {
    guard let pattern = staticTraversalPattern else {
      throw structureDiagnostics(
        "A single static variable reference or wildcard pattern is required: only attribute access, indexing with constant keys, or wildcard steps using splat expression syntax. No calculations, function calls, template expressions, etc are allowed here.",
        range)
    }
    return pattern
  }

  /// The expression as a function call, such as `f(a, b)`.
  ///
  /// - Throws: A diagnostic if ``staticCall`` is `nil`.
  public func requireStaticCall() throws(HCLDiagnostics) -> HCLStaticCall {
    guard let call = staticCall else {
      throw structureDiagnostics("A static function call is required.", startRange)
    }
    return call
  }

  /// The element expressions of a list construct, such as `[a, b]`.
  ///
  /// - Throws: A diagnostic if ``staticElements`` is `nil`.
  public func requireStaticElements() throws(HCLDiagnostics) -> [any HCLExpression] {
    guard let elements = staticElements else {
      throw structureDiagnostics("A static list expression is required.", startRange)
    }
    return elements
  }

  /// The key and value expressions of a map construct, such as `{ a = b }`,
  /// in source order.
  ///
  /// - Throws: A diagnostic if ``staticPairs`` is `nil`.
  public func requireStaticPairs() throws(HCLDiagnostics) -> [HCLKeyValuePair] {
    guard let pairs = staticPairs else {
      throw structureDiagnostics("A static map expression is required.", startRange)
    }
    return pairs
  }
}

/// The diagnostics for an expression without the required structure.
private func structureDiagnostics(_ detail: String, _ range: HCLRange) -> HCLDiagnostics {
  [
    .error("Invalid expression", detail: detail, subject: range)
  ]
}
