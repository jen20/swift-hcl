extension HCLExpression {
  /// Whether the expression came from a JSON document.
  ///
  /// A caller that is not tied to one syntax should not use it, but
  /// should evaluate the expression or use the static analysis functions.
  /// A JSON expression reads its source in another way for each
  /// evaluation context: without one, a string is its literal text, not a
  /// template. A caller that knows that an expression came from JSON can
  /// rely on that in rare cases.
  ///
  /// It gives `false` for an expression that wraps a JSON expression, even
  /// if the wrapper keeps the special evaluation.
  public var isJSON: Bool {
    self is HCLJSON.Expression
  }
}

extension HCLBody {
  /// Whether the body came from a JSON document.
  ///
  /// A caller that is not tied to one syntax should not use it, but
  /// should use the schema or attribute methods of the body. A JSON body
  /// reads the same JSON shapes in other ways for other schemas, so a
  /// caller may need to analyze it first in rare cases.
  ///
  /// It gives `false` for a body that wraps a JSON body, even if the
  /// wrapper keeps the special decoding.
  public var isJSON: Bool {
    self is HCLJSON.Body
  }
}
