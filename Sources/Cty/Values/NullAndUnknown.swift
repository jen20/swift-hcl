extension CtyValue {
  /// A null value of the given type.
  ///
  /// A null value can have any type, but operating on it triggers a
  /// precondition failure. Use nulls sparingly—especially in expressions
  /// authored by users—because null values make runtime errors more likely
  /// where static type checking cannot catch them.
  public static func null(_ type: CtyType) -> CtyValue {
    CtyValue(type: type, storage: .null)
  }
}

extension CtyType {
  /// The dynamic type, which stands for a type that is not yet
  /// known.
  ///
  /// Its meaning is undefined in cty, but an application can use it to
  /// type-check an expression in which some types are not yet known. Its
  /// only valid value is an unknown value, so every operation on it gives
  /// an unknown result.
  public static let dynamic = CtyType(.dynamic)
}

extension CtyValue {
  /// The content of an unknown value: what is known about the value that
  /// it stands for.
  package struct Unknown: Sendable, Equatable {
    /// The facts that limit the content of the value, or `nil` if there
    /// are none.
    package var refinement: Refinement?

    /// An unknown value about which nothing is known. Every unknown value
    /// starts as one.
    static let totally = Unknown(refinement: nil)
  }

  /// An unknown value of the given type: a placeholder for a value that is
  /// not yet known.
  ///
  /// cty gives unknown values no meaning, but an application can use them
  /// for partial evaluation. An operation on an unknown value gives an
  /// unknown result.
  public static func unknown(_ type: CtyType) -> CtyValue {
    CtyValue(type: type, storage: .unknown(.totally))
  }

  /// The unknown value of the dynamic type, its only valid value.
  ///
  /// It stands for a value whose type and content are both unknown.
  public static let dynamic = CtyValue.unknown(.dynamic)
}
