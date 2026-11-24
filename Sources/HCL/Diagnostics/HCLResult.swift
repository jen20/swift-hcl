/// A value together with the diagnostics of the work that made it.
///
/// HCL often gives a useful value and diagnostics at the same time: warnings
/// with a complete value, or errors with the part that was valid. Use
/// ``get()`` when only a value without errors is of use, or
/// ``requireValue()`` if the value is optional and must be there. Read both
/// properties to report problems or to go on with a partial value.
///
/// ```swift
/// let region = try expression.evaluate(in: context).get()
/// ```
public struct HCLResult<Value> {
  /// The value. If ``diagnostics`` has errors, it can be incomplete or a
  /// placeholder.
  public var value: Value

  /// The errors and warnings.
  public var diagnostics: HCLDiagnostics

  /// Creates a result from a value and its diagnostics.
  public init(_ value: Value, diagnostics: HCLDiagnostics = []) {
    self.value = value
    self.diagnostics = diagnostics
  }

  /// The value, if there are no errors.
  ///
  /// If the type of the value is optional, the value can be `nil`. Use
  /// ``requireValue()`` to unwrap it.
  ///
  /// This drops warnings. Read ``diagnostics`` to show them.
  ///
  /// - Throws: All of the diagnostics, if any of them is an error.
  public func get() throws(HCLDiagnostics) -> Value {
    if diagnostics.hasErrors { throw diagnostics }
    return value
  }

  /// The result with the same diagnostics and a transformed value.
  public func map<NewValue, Failure: Error>(
    _ transform: (Value) throws(Failure) -> NewValue
  ) throws(Failure) -> HCLResult<NewValue> {
    HCLResult<NewValue>(try transform(value), diagnostics: diagnostics)
  }

  /// Both parts, for a pattern that binds them in one statement.
  package var pair: (value: Value, diagnostics: HCLDiagnostics) {
    (value, diagnostics)
  }
}

extension HCLResult: Sendable where Value: Sendable {}

extension HCLResult {
  /// The unwrapped value, if there is one and there are no errors.
  ///
  /// This drops warnings. Read ``diagnostics`` to show them.
  ///
  /// - Throws: All of the diagnostics, if any of them is an error. If there
  ///   is no error and no value, the diagnostics with a "Missing value"
  ///   error at the end.
  public func requireValue<Wrapped>() throws(HCLDiagnostics) -> Wrapped
  where Value == Wrapped? {
    guard let value = try get() else {
      throw diagnostics + [
        .error("Missing value", detail: "The operation gave no value and no error.")
      ]
    }
    return value
  }
}
