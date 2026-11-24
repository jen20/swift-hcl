/// A type that encodes and decodes itself with a single value container: a
/// Boolean, a string or a number.
protocol CtyCodablePrimitive {
  /// The cty type that suits the type.
  static var impliedCtyType: CtyType { get }
  /// The value that a trace of a Swift type gives to its initializer.
  static var probe: Self { get }
  /// What the value writes into an encoder.
  var encodedRecord: CtyCodableEncodingContext.Record { get }
}

extension Bool: CtyCodablePrimitive {
  static var impliedCtyType: CtyType { .bool }
  static var probe: Bool { false }
  var encodedRecord: CtyCodableEncodingContext.Record { .bool(self) }
}

extension String: CtyCodablePrimitive {
  static var impliedCtyType: CtyType { .string }
  static var probe: String { "" }
  var encodedRecord: CtyCodableEncodingContext.Record { .string(self) }
}

extension CtyCodablePrimitive where Self: Numeric {
  static var impliedCtyType: CtyType { .number }
  static var probe: Self { 0 }
}

extension CtyCodablePrimitive where Self: FixedWidthInteger & SignedInteger {
  var encodedRecord: CtyCodableEncodingContext.Record { .int(Int64(self), type: Self.self) }
}

extension CtyCodablePrimitive where Self: FixedWidthInteger & UnsignedInteger {
  var encodedRecord: CtyCodableEncodingContext.Record { .uint(UInt64(self), type: Self.self) }
}

extension CtyCodablePrimitive where Self: BinaryFloatingPoint {
  var encodedRecord: CtyCodableEncodingContext.Record { .double(Double(self), type: Self.self) }
}

extension Int: CtyCodablePrimitive {}
extension Int8: CtyCodablePrimitive {}
extension Int16: CtyCodablePrimitive {}
extension Int32: CtyCodablePrimitive {}
extension Int64: CtyCodablePrimitive {}
extension UInt: CtyCodablePrimitive {}
extension UInt8: CtyCodablePrimitive {}
extension UInt16: CtyCodablePrimitive {}
extension UInt32: CtyCodablePrimitive {}
extension UInt64: CtyCodablePrimitive {}
extension Float: CtyCodablePrimitive {}
extension Double: CtyCodablePrimitive {}
