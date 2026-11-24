/// A conversion from the values of one cty type to another type.
///
/// Applications that use cty have the same conversion rules, so that values
/// keep their meaning when they pass from one application to another.
///
/// There are two kinds of conversion. Some always succeed for a value of the
/// source type that is not null, such as a number to a string. Others can
/// fail, because they work for only some values of the source type, such as
/// a string to a number. A ``Policy`` says which kinds to accept. Without
/// one, only a conversion of the first kind is accepted:
///
/// ```swift
/// let toString = CtyConversion(from: .number, to: .string)!
/// try toString(8080) // "8080"
///
/// CtyConversion(from: .string, to: .number) // nil
///
/// let toNumber = CtyConversion(from: .string, to: .number, allowing: .valueDependent)!
/// try toNumber("8080") // 8080
/// try toNumber("http") // throws an error
/// ```
///
/// To convert one value, use ``CtyValue/converted(to:)``. A conversion
/// between two types is useful to find out whether one exists, or to convert
/// many values.
///
/// The conversions walk types and values with a stack on the heap, so they
/// work at any depth.
public struct CtyConversion: Sendable {
  /// The kinds of conversion that a choice between types can use.
  public enum Policy: Hashable, Sendable {
    /// Only conversions that succeed for every value of the source type
    /// that is not null, such as a number to a string.
    case guaranteed

    /// Also conversions that fail for some values of the source type, such
    /// as a string to a number. The conversion throws an error for such a
    /// value.
    case valueDependent
  }

  indirect enum Storage: Sendable {
    /// A conversion that `getConversion` made.
    case node(ConversionNode)
    /// A conversion that always gives `CtyValue.dynamic`.
    case dynamic
    /// Two conversions in a chain: the first
    /// conversion, and if it succeeds, the second one on the same input.
    case chain(CtyConversion, CtyConversion)
  }

  let storage: Storage

  init(_ storage: Storage) {
    self.storage = storage
  }

  /// The conversion between the types, or `nil` if there is none.
  ///
  /// - Parameters:
  ///   - source: The type of the values to convert.
  ///   - target: The type to convert to.
  ///   - policy: The kinds of conversion to accept.
  public init?(
    from source: CtyType, to target: CtyType, allowing policy: Policy = .guaranteed
  ) {
    let conversion = CtyConvert.callerConversion(
      CtyConvert.getConversion(source, target, unsafe: policy == .valueDependent)
    ).run()
    guard let conversion else { return nil }
    self = conversion
  }

  /// Converts the value.
  ///
  /// - Throws: The error of the conversion. An error about a part of
  ///   the value is a ``CtyPathError``.
  /// - Precondition: The value is of the source type of the conversion or of
  ///   type ``CtyType/dynamic``.
  public func callAsFunction(_ value: CtyValue) throws -> CtyValue {
    try deferred(value).run()
  }

  func deferred(_ value: CtyValue) -> Deferred<CtyValue> {
    switch storage {
    case .node(let node):
      CtyConvert.apply(node, to: value, at: nil)
    case .dynamic:
      .value(.dynamic)
    case .chain(let first, let second):
      // The second conversion gets the input, not the output of the
      // first one.
      first.deferred(value).then { _ in second.deferred(value) }
    }
  }
}

extension CtyValue {
  /// The value converted to the type.
  ///
  /// ```swift
  /// let port = try CtyValue.string("8080").converted(to: .number)
  /// ```
  ///
  /// - Throws: A ``CtyError`` with the reason if there is no conversion, or
  ///   the error of the conversion if it does not work for the value. An
  ///   error about a part of the value is a ``CtyPathError``.
  public func converted(to type: CtyType) throws -> CtyValue {
    try CtyConvert.convertDeferred(self, type).run()
  }
}

extension CtyType {
  /// The most general type to which all of the types convert, and the
  /// conversion of each type to it, or `nil` if there is no such type or
  /// no types.
  ///
  /// The conversion of a type that is already the result type is `nil`.
  ///
  /// ``dynamic`` is a special case. If the list has it and other types, it
  /// does not affect the choice of the result type, and its conversion
  /// converts the final value to the result type later, with an error if it
  /// cannot. If all of the types are ``dynamic``, so is the result.
  ///
  /// ```swift
  /// CtyType.unified([.number, .string])?.type // string
  ///
  /// let types: [CtyType] = [.list(.number), .set(.string)]
  /// CtyType.unified(types) // nil
  /// CtyType.unified(types, allowing: .valueDependent)?.type // list(number)
  /// ```
  ///
  /// - Parameters:
  ///   - types: The types to unify.
  ///   - policy: The kinds of conversion to use. With
  ///     ``CtyConversion/Policy/valueDependent``, a conversion that fails
  ///     for some values is used where no other conversion is available.
  public static func unified(
    _ types: [CtyType], allowing policy: CtyConversion.Policy = .guaranteed
  ) -> (type: CtyType, conversions: [CtyConversion?])? {
    CtyConvert.unifyDeferred(types, unsafe: policy == .valueDependent).run()
  }
}

extension CtyConvert {
  static func convertDeferred(_ value: CtyValue, _ type: CtyType) -> Deferred<CtyValue> {
    .later {
      if value.type == type.withoutOptionalAttributes() {
        return .value(value)
      }
      guard let node = getConversion(value.type, type, unsafe: true).run() else {
        throw CtyError(mismatchMessageDeferred(value.type, type).run())
      }
      return apply(node, to: value, at: nil)
    }
  }
}
