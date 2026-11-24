// Swift String == compares strings by canonical equivalence, so "é" in
// NFC and in NFD are equal. Lookups of keys that come from input, such
// as the keys of a JSON object, use these to match the Unicode scalars
// exactly.

extension Dictionary where Key == String {
  /// The value for a key with the same Unicode scalars as the given one.
  /// A key that is only canonically equivalent does
  /// not match.
  package subscript(exactKey key: String) -> Value? {
    guard let index = index(forKey: key),
      keys[index].unicodeScalars.elementsEqual(key.unicodeScalars)
    else { return nil }
    return values[index]
  }
}

extension Set where Element == String {
  /// Whether the set has a string with the same Unicode scalars as the
  /// given one.
  package func contains(exactString string: String) -> Bool {
    guard let index = firstIndex(of: string) else { return false }
    return self[index].unicodeScalars.elementsEqual(string.unicodeScalars)
  }
}
