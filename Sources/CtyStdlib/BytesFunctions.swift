import Cty
import Foundation

extension CtyCapsule where Wrapped == Data {
  /// A capsule type for raw buffers, for applications that need to support
  /// them in addition to UTF-8 strings. The functions on bytes use it.
  ///
  /// JSON encodes the value as base64.
  public static var bytes: CtyCapsule<Data> { bytesCapsule }
}

private let bytesCapsule = CtyCapsule<Data>(
  "bytes",
  operations: .init(describe: { buffer in
    let digits = buffer.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }
    return "bytes(\(digits.joined(separator: " ")))"
  }))

extension CtyValue {
  /// The bytes of an argument whose parameter has the bytes type.
  fileprivate var bytes: Data { CtyCapsule.bytes.wrappedValue(of: self) ?? Data() }
}

extension CtyFunction {
  /// Returns the total number of bytes in the given buffer.
  public static let bytesLength = CtyFunction(
    description: "Returns the total number of bytes in the given buffer.",
    parameters: [.init(name: "buf", type: CtyCapsule.bytes.type, accepting: .dynamicType)],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in .number(args[0].bytes.count) }
  )

  /// Extracts a subslice from the given buffer.
  public static let bytesSlice = CtyFunction(
    description: "Extracts a subslice from the given buffer.",
    parameters: [
      .init(name: "buf", type: CtyCapsule.bytes.type, accepting: .dynamicType),
      .init(name: "offset", type: .number, accepting: .dynamicType),
      .init(name: "length", type: .number, accepting: .dynamicType),
    ],
    returning: CtyCapsule.bytes.type,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let buffer = args[0].bytes
      let offset = try args[1].readInt()
      let length = try args[2].readInt()

      if offset < 0 || length < 0 {
        throw CtyError("offset and length must be non-negative")
      }
      if offset > buffer.count {
        throw CtyError("offset \(offset) is greater than total buffer length \(buffer.count)")
      }
      let (end, overflow) = offset.addingReportingOverflow(length)
      if overflow || end > buffer.count {
        throw CtyError(
          "offset \(offset) + length \(length) is greater than total buffer length \(buffer.count)")
      }
      let start = buffer.startIndex
      return CtyCapsule.bytes(Data(buffer[(start + offset)..<(start + end)]))
    }
  )
}
