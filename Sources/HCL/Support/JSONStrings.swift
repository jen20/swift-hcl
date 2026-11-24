// The JSON parser decodes one string token, and checks one number token,
// with the error offsets of the Go version of HCL. These functions read the
// token with JSONWire in Cty (JSONWire.swift), which the cty JSON decoder
// uses too.

import Cty

/// The result of the decoding of a JSON string.
enum JSONStringResult: Equatable {
  /// The string, with escapes decoded. Each byte of invalid UTF-8 and each
  /// escaped surrogate that is not in a valid pair is U+FFFD.
  case string(String)
  /// A syntax error at the offset: the input ends too soon or has an
  /// invalid escape.
  case syntaxError(offset: Int)
}

/// Decodes the bytes as one JSON string.
func decodeJSONString(_ bytes: ArraySlice<UInt8>) -> JSONStringResult {
  let b = Array(bytes)
  guard let first = b.first else { return .syntaxError(offset: 0) }
  guard first == UInt8(ascii: "\"") else {
    // Unreachable for the HCL JSON scanner, which makes a string token
    // only from a quote.
    return .syntaxError(offset: 1)
  }
  let end: Int
  do {
    end = try JSONWire.consumeString(b, from: 0, to: b.count)
  } catch {
    return .syntaxError(offset: error.offset)
  }
  // Unreachable trailing bytes: a string token ends at its closing quote.
  guard end == b.count else { return .syntaxError(offset: end) }
  return .string(JSONWire.unquote(b, in: 0..<end))
}

/// Whether the bytes are one JSON number: an optional minus, an integer
/// part without leading zeros, an optional fraction and an optional exponent.
func isValidJSONNumber(_ bytes: ArraySlice<UInt8>) -> Bool {
  let b = Array(bytes)
  guard !b.isEmpty, let end = try? JSONWire.consumeNumber(b, from: 0, to: b.count) else {
    return false
  }
  return end == b.count
}
