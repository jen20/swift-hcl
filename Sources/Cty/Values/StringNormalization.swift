import Foundation

// cty strings are in Unicode Normalization Form C (NFC), as Unicode
// Standard Annex #15 defines it. The functions that work with parts of
// strings treat a string as a sequence of grapheme clusters, as Unicode
// Standard Annex #29 defines them, and never break a string inside a
// grapheme cluster. A Swift `Character` is a grapheme cluster.

extension CtyValue {
  /// The string as a string value holds it: in Unicode Normalization
  /// Form C.
  ///
  /// It has the same effect as making a value with ``string(_:)`` and
  /// reading it with ``stringValue``. Normalize a string before you compare
  /// it with one from a value, scalar for scalar.
  public static func normalizedString(_ string: String) -> String {
    string.precomposedStringWithCanonicalMapping
  }

  /// The part of a known prefix of a string that is safe to match, byte
  /// for byte, against the start of another string in Normalization Form
  /// C.
  ///
  /// The function normalizes the prefix to NFC. Then it removes the
  /// characters at the end that could become other characters if more
  /// text came after them. For example, it removes a Latin letter at the
  /// end, because a combining diacritic after it would change it. It also
  /// removes the last grapheme cluster, because more text could extend it,
  /// unless the cluster is one of some delimiters that never combine, such
  /// as `-`, `:` and a space.
  ///
  /// Use it when the rest of the string can be any input. If the rest can
  /// never start with a combining mark, ``normalizedString(_:)`` is enough.
  public static func safeKnownPrefix(of prefix: String) -> String {
    let prefix = normalizedString(prefix)
    let scalars = Array(prefix.unicodeScalars)

    // A streaming parser that reads a Unicode string in chunks does the
    // same: it finds the prefix of its buffer that is safe to process
    // without more input. TR15 section 13.1 "Buffering with Unicode
    // Normalization" describes it:
    // https://unicode.org/reports/tr15/#Buffering_with_Unicode_Normalization
    //
    // Find the last scalar that could start a sequence of scalars that
    // combine, and remove that scalar and everything after it.
    if let lastBoundary = NFCProperties.lastBoundary(scalars), lastBoundary != scalars.count {
      // The prefix is already shorter. The check below needs the complete
      // prefix, so stop here.
      var result = ""
      result.unicodeScalars.append(contentsOf: scalars[..<lastBoundary])
      return result
    }

    // The last grapheme cluster could grow with more input, so it is held
    // back. That is the last Character.
    //
    // The grapheme cluster rules are not designed for prefix matching, so
    // this step is conservative. It removes the last grapheme cluster,
    // except for some single scalars that never combine with the scalars
    // after them and that are common in practice.
    guard let suspect = prefix.last else { return prefix }
    if sequenceMustEndGraphemeCluster(suspect) {
      return prefix
    }
    return String(prefix.dropLast())
  }

  /// A heuristic that keeps the last grapheme cluster of a prefix if it is
  /// one scalar that no grapheme cluster rule extends.
  ///
  /// Adding scalars to this set is safe. Removing one can loosen
  /// refinements, so a result that was known can become unknown.
  private static func sequenceMustEndGraphemeCluster(_ s: Character) -> Bool {
    // Treat a grapheme cluster of two or more scalars as one that more text
    // can extend.
    let scalars = s.unicodeScalars
    guard scalars.count == 1, let r = scalars.first else { return false }

    // The set holds delimiters that are common in text for people and for
    // machines, such as JSON. It has no letters or digits of any script,
    // because those are the most likely to get combining rules in current
    // or future Unicode versions.
    return "-_:;/\\,.(){}[]|?!~ \t@#$%^&*+\"'".unicodeScalars.contains(r)
  }
}

/// The normalization properties of Unicode scalars that the search for
/// the last NFC boundary uses.
///
/// Swift gives the canonical combining
/// class, and Foundation gives the decompositions. The pairs of
/// scalars that compose come from the decompositions of the scalars in
/// planes 0 and 1, the first time that they are needed.
private enum NFCProperties {
  static let maxNonStarters = 30

  /// The scalars that can combine with a scalar after them, and the
  /// scalars that can combine with a scalar before them.
  static let compositionPairs: (forward: Set<Unicode.Scalar>, backward: Set<Unicode.Scalar>) = {
    var forward = Set<Unicode.Scalar>()
    var backward = Set<Unicode.Scalar>()
    // Hangul: a leading consonant combines with a vowel, and an LV
    // syllable combines with a trailing consonant.
    for v in UInt32(0x1100)...0x1112 { forward.insert(Unicode.Scalar(v)!) }
    for v in UInt32(0x1161)...0x1175 { backward.insert(Unicode.Scalar(v)!) }
    for v in UInt32(0x11A8)...0x11C2 { backward.insert(Unicode.Scalar(v)!) }
    for v in stride(from: UInt32(0xAC00), through: 0xD7A3, by: 28) {
      forward.insert(Unicode.Scalar(v)!)
    }
    // Each primary composite in planes 0 and 1 (plane 2 has only
    // singleton decompositions) is the composition of a pair.
    for v in UInt32(0)..<0x20000 {
      guard let c = Unicode.Scalar(v), !(0xAC00...0xD7A3).contains(v) else { continue }
      let properties = c.properties
      guard properties.generalCategory != .unassigned,
        !properties.isFullCompositionExclusion,
        properties.canonicalCombiningClass == .notReordered
      else { continue }
      let d = canonicalDecomposition(c)
      guard d.count >= 2 else { continue }
      // The canonical decomposition of a pair puts the second scalar last.
      backward.insert(d[d.count - 1])
      var head = ""
      head.unicodeScalars.append(contentsOf: d.dropLast())
      let first = Array(head.precomposedStringWithCanonicalMapping.unicodeScalars)
      forward.insert(first.count == 1 ? first[0] : d[0])
    }
    return (forward, backward)
  }()

  static func canonicalDecomposition(_ s: Unicode.Scalar) -> [Unicode.Scalar] {
    Array(String(s).decomposedStringWithCanonicalMapping.unicodeScalars)
  }

  static func compatibilityDecomposition(_ s: Unicode.Scalar) -> [Unicode.Scalar] {
    Array(String(s).decomposedStringWithCompatibilityMapping.unicodeScalars)
  }

  static func ccc(_ s: Unicode.Scalar) -> UInt8 {
    s.properties.canonicalCombiningClass.rawValue
  }

  static func combinesBackward(_ s: Unicode.Scalar) -> Bool {
    compositionPairs.backward.contains(s)
  }

  /// Whether the scalar is a starter for stream-safe text processing. A
  /// scalar that combines backward counts as a non-starter.
  static func isNonStarter(_ s: Unicode.Scalar) -> Bool {
    ccc(s) != 0 || combinesBackward(s)
  }

  /// Whether no scalar before or after the scalar can change it in NFC.
  static func isInert(_ s: Unicode.Scalar) -> Bool {
    ccc(s) == 0
      && !combinesBackward(s)
      && !compositionPairs.forward.contains(s)
      && canonicalDecomposition(s) == [s]
  }

  /// The number of leading and trailing non-starters in the compatibility
  /// decomposition of the scalar.
  static func nonStarters(_ s: Unicode.Scalar) -> (leading: Int, trailing: Int) {
    if (0xAC00...0xD7A3).contains(s.value) {
      // A Hangul syllable decomposes to jamo that combine backward.
      return (0, (s.value - 0xAC00) % 28 == 0 ? 1 : 2)
    }
    let d = compatibilityDecomposition(s)
    let leading = d.prefix(while: isNonStarter).count
    let trailing = d.reversed().prefix(while: isNonStarter).count
    return (leading, trailing)
  }

  /// The index of the scalar at the last NFC boundary, or `nil` if the
  /// scalars have no boundary.
  static func lastBoundary(_ scalars: [Unicode.Scalar]) -> Int? {
    guard let last = scalars.last else { return nil }
    if isInert(last) { return scalars.count }

    var ss = 0
    func backwards(_ s: Unicode.Scalar) -> (starter: Bool, overflow: Bool) {
      let (leading, trailing) = nonStarters(s)
      let c = ss + trailing
      if c > maxNonStarters { return (false, true) }
      ss = c
      return (leading == 0, false)
    }

    var i = scalars.count - 1
    var v = backwards(last)
    while !v.starter {
      if i == 0 { return nil }
      v = backwards(scalars[i - 1])
      if v.overflow { break }
      i -= 1
    }
    return i
  }
}
