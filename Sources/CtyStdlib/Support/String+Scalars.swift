// The text operations of the string functions. They work on UTF-8 bytes and
// on scalars, and not on Swift characters: a `Character` joins "\r\n" and a
// letter with its combining marks, and Swift compares strings by canonical
// equivalence.
//
// cty maps case with the simple case mappings of UnicodeData.txt, one scalar
// to one scalar. Swift has only the full mappings of SpecialCasing.txt, which
// can give more than one scalar, such as "SS" for "ß". Where the full
// mapping gives more than one scalar, these functions use the simple
// mapping that UnicodeData.txt gives for those scalars: the titlecase
// mapping for the Greek letters with a subscript iota, "i" for the
// lowercase of "İ", and else no change. The Unicode version of Swift can
// differ from that of Go.

extension Unicode.Scalar {
  var simpleUppercase: Unicode.Scalar {
    if let mapped = properties.uppercaseMapping.onlyScalar { return mapped }
    // The letters with a subscript iota: their simple uppercase mapping is
    // their titlecase mapping, such as U+1F88 for U+1F80.
    return properties.titlecaseMapping.onlyScalar ?? self
  }

  var simpleLowercase: Unicode.Scalar {
    if let mapped = properties.lowercaseMapping.onlyScalar { return mapped }
    // U+0130 LATIN CAPITAL LETTER I WITH DOT ABOVE is the only letter whose
    // full lowercase mapping has more than one scalar.
    return self == "\u{130}" ? "i" : self
  }

  fileprivate var simpleTitlecase: Unicode.Scalar {
    properties.titlecaseMapping.onlyScalar ?? self
  }

  /// Whether the letter after this scalar starts a word.
  fileprivate var separatesWords: Bool {
    if isASCII {
      switch self {
      case "0"..."9", "a"..."z", "A"..."Z", "_": return false
      default: return true
      }
    }
    return properties.isWhitespace
  }
}

extension String {
  /// The string with one uppercase scalar for each scalar.
  var simpleUppercased: String { String(mappingScalars(\.simpleUppercase)) }

  /// The string with one lowercase scalar for each scalar.
  var simpleLowercased: String { String(mappingScalars(\.simpleLowercase)) }

  /// The string with the first letter of each word in titlecase.
  var wordsCapitalized: String {
    var previous: Unicode.Scalar = " "
    return String(
      mappingScalars { scalar in
        defer { previous = scalar }
        return previous.separatesWords ? scalar.simpleTitlecase : scalar
      })
  }

  /// The string without the whitespace at its start and end.
  var trimmingWhitespace: String { trimmingScalars(where: \.properties.isWhitespace) }

  /// The string without the scalars at its start and end that match.
  func trimmingScalars(where matches: (Unicode.Scalar) -> Bool) -> String {
    let scalars = unicodeScalars
    guard let first = scalars.firstIndex(where: { !matches($0) }),
      let last = scalars.lastIndex(where: { !matches($0) })
    else { return "" }
    return String(scalars[first...last])
  }

  /// The string without the prefix, if it starts with those bytes.
  func removingPrefix(_ prefix: String) -> String {
    guard utf8.starts(with: prefix.utf8) else { return self }
    return String(decoding: utf8.dropFirst(prefix.utf8.count), as: UTF8.self)
  }

  /// The string without the suffix, if it ends with those bytes.
  func removingSuffix(_ suffix: String) -> String {
    guard utf8.suffix(suffix.utf8.count).elementsEqual(suffix.utf8) else { return self }
    return String(decoding: utf8.dropLast(suffix.utf8.count), as: UTF8.self)
  }

  /// The parts of the string between the separators, found by their bytes.
  /// An empty separator gives each scalar as a part.
  func components(separatedByUTF8 separator: String) -> [String] {
    if separator.isEmpty { return unicodeScalars.map { String($0) } }
    return Array(utf8)
      .split(separator: Array(separator.utf8), omittingEmptySubsequences: false)
      .map { String(decoding: $0, as: UTF8.self) }
  }

  /// The string with each occurrence of the old bytes replaced. Empty old
  /// text matches at the start and after each scalar.
  func replacingUTF8(_ old: String, with new: String) -> String {
    if old.isEmpty { return unicodeScalars.reduce(into: new) { $0 += String($1) + new } }
    return String(
      decoding: Array(utf8).replacing(Array(old.utf8), with: Array(new.utf8)), as: UTF8.self)
  }

  private func mappingScalars(_ transform: (Unicode.Scalar) -> Unicode.Scalar)
    -> UnicodeScalarView
  {
    var result = UnicodeScalarView()
    for scalar in unicodeScalars { result.append(transform(scalar)) }
    return result
  }

  /// The scalar of the string, if it has exactly one.
  fileprivate var onlyScalar: Unicode.Scalar? {
    unicodeScalars.count == 1 ? unicodeScalars.first : nil
  }
}
