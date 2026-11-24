// A dictionary has no order. Code whose result can show the order of the
// keys goes through them in the byte order of their UTF-8, so that the same
// input always gives the same result.

/// Whether `a` sorts before `b` in the byte order of their UTF-8.
package func utf8Less(_ a: String, _ b: String) -> Bool {
  a.utf8.lexicographicallyPrecedes(b.utf8)
}

extension Sequence where Element == String {
  /// The strings in the byte order of their UTF-8.
  package func sortedByUTF8() -> [String] {
    sorted(by: utf8Less)
  }
}

extension Dictionary where Key == String {
  /// The keys and values in the byte order of the UTF-8 of the keys.
  package func sortedByUTF8() -> [(key: String, value: Value)] {
    sorted { utf8Less($0.key, $1.key) }
  }
}
