/// The kinds of primitive type.
enum PrimitiveKind: Hashable, Sendable {
  case bool
  case number
  case string

  var friendlyName: String {
    switch self {
    case .bool: "bool"
    case .number: "number"
    case .string: "string"
    }
  }
}

/// Whether two numbers are equal for raw equality and for cty equality.
///
/// Integers must be equal exactly. Other numbers are equal if they have the
/// same shortest decimal text, which is the text of the cty JSON encoding.
/// cty promises to keep only numbers that can come from decimal text, and
/// numbers often go to decimal text and back. The one exception to the
/// text rule is that -0 equals +0.
func rawNumberEqual(_ a: BigNumber.Float, _ b: BigNumber.Float) -> Bool {
  if a.sign != b.sign { return false }

  let aAccuracy = a.integerAccuracy
  let bAccuracy = b.integerAccuracy
  if aAccuracy != bAccuracy {
    // Only one is an exact integer, so they are not equal.
    return false
  }
  if aAccuracy == .exact {
    return a.integer == b.integer
  }

  var aText = a.text(format: "f")
  var bText = b.text(format: "f")
  if aText == "-0" { aText = "0" }
  if bText == "-0" { bText = "0" }
  return aText == bText
}

extension CtyType {
  /// The number type. A number is an arbitrary-precision decimal number.
  /// It can be read as a Swift numeric type if it is in the range of that
  /// type.
  public static let number = CtyType(.primitive(.number))

  /// The string type. A string is a sequence of Unicode scalars in
  /// Normalization Form C.
  public static let string = CtyType(.primitive(.string))

  /// The boolean type. Its two values are ``CtyValue/true`` and
  /// ``CtyValue/false``.
  public static let bool = CtyType(.primitive(.bool))

  /// Whether the type is a primitive type: number, string or bool.
  package var isPrimitiveType: Bool {
    if case .primitive = storage { return true }
    return false
  }
}

extension CtyValue {
  /// The true value of type bool.
  public static let `true` = CtyValue(type: .bool, storage: .bool(true))

  /// The false value of type bool.
  public static let `false` = CtyValue(type: .bool, storage: .bool(false))

  /// The number zero.
  ///
  /// Some operations treat this value and its copies, marked or in a
  /// collection, apart from other values that are equal to it.
  public static let zero = CtyValue(
    type: .number, storage: .number(BigNumber.Float(Double(0)), identity: .zero))

  /// The number positive infinity.
  ///
  /// Some operations treat this value and its copies, marked or in a
  /// collection, apart from other values that are equal to it.
  public static let positiveInfinity = CtyValue(
    type: .number, storage: .number(.infinity(isNegative: false), identity: .positiveInfinity))

  /// The number negative infinity.
  ///
  /// Some operations treat this value and its copies, marked or in a
  /// collection, apart from other values that are equal to it.
  public static let negativeInfinity = CtyValue(
    type: .number, storage: .number(.infinity(isNegative: true), identity: .negativeInfinity))
}
