import Foundation

// Reads of values that can fail, for a program that does not know what a
// value is. The properties such as `stringValue` are for a value that the
// program already examined.

extension CtyValue {
  /// The string of the value, in Unicode Normalization Form C.
  ///
  /// - Throws: ``CtyError`` if the value is not a string, or if it is null,
  ///   unknown or marked.
  public func asString() throws(CtyError) -> String {
    try requireContent(.string)
    return stringValue
  }

  /// The Swift value of a value of type bool.
  ///
  /// - Throws: ``CtyError`` if the value is not a bool, or if it is null,
  ///   unknown or marked.
  public func asBool() throws(CtyError) -> Bool {
    try requireContent(.bool)
    return boolValue
  }

  /// The number as an `Int`.
  ///
  /// - Throws: ``CtyError`` if the value is not a whole number in the range
  ///   of `Int`, or if it is null, unknown or marked.
  public func asInt() throws(CtyError) -> Int {
    try requireContent(.number)
    guard let value = intValue else {
      throw CtyError("a whole number from \(Int.min) to \(Int.max) is required")
    }
    return value
  }

  /// The number rounded to the nearest `Double`.
  ///
  /// Use ``doubleValue`` to get only a number that a `Double` is equal to.
  ///
  /// - Throws: ``CtyError`` if the value is not a number, if it is finite
  ///   and out of the range of `Double`, or if it is null, unknown or
  ///   marked.
  public func asDouble() throws(CtyError) -> Double {
    try requireContent(.number)
    let (value, accuracy) = numberStorage.double
    if accuracy != .exact && value.isInfinite {
      throw CtyError("the number is out of the range of Double")
    }
    return value
  }

  /// The number as a `Decimal`.
  ///
  /// - Throws: ``CtyError`` if the value is not a number that a `Decimal` is
  ///   equal to, or if it is null, unknown or marked.
  public func asDecimal() throws(CtyError) -> Decimal {
    try requireContent(.number)
    guard let value = decimalValue else {
      throw CtyError("the number does not fit in a Decimal")
    }
    return value
  }

  /// Throws if the value does not have content of the primitive type.
  private func requireContent(_ required: CtyType) throws(CtyError) {
    let problem: String? =
      if isMarked {
        "the value has marks"
      } else if type != required {
        "the value is \(type == .dynamic ? "unknown" : type.friendlyName)"
      } else if isNull {
        "the value is null"
      } else if !isKnown {
        "the value is unknown"
      } else {
        nil
      }
    if let problem {
      throw CtyError("\(required.friendlyName) is required, but \(problem)")
    }
  }
}

extension CtyValue {
  /// The attribute of an object, or the element of a map, with the name.
  ///
  /// The result is `nil` if the value has none, or if it is null or of
  /// another type. An unknown value gives an unknown result. The result has
  /// the marks of the value.
  ///
  /// ```swift
  /// let port = try config["server"]?["port"]?.asInt()
  /// ```
  public subscript(name: String) -> CtyValue? {
    let (value, marks) = unmarked()
    if value.isNull { return nil }
    let result: CtyValue
    switch value.type.kind {
    case .dynamic:
      result = .dynamic
    case .object(let object):
      guard object[name] != nil else { return nil }
      result = value.attribute(named: name)
    case .map:
      let key = CtyValue.string(name)
      if value.hasElement(at: key) == .false { return nil }
      result = value.element(at: key)
    default:
      return nil
    }
    return result.withMarks(marks)
  }

  /// The element of a list or a tuple at the index, from zero.
  ///
  /// The result is `nil` if the value has none, or if it is null or of
  /// another type. An unknown value gives an unknown result. The result has
  /// the marks of the value.
  public subscript(index: Int) -> CtyValue? {
    let (value, marks) = unmarked()
    if value.isNull || index < 0 { return nil }
    let key = CtyValue.number(index)
    switch value.type.kind {
    case .dynamic:
      return .dynamic.withMarks(marks)
    case .list, .tuple:
      if value.hasElement(at: key) == .false { return nil }
      return value.element(at: key).withMarks(marks)
    default:
      return nil
    }
  }
}
