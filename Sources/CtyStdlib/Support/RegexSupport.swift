enum RegexSupport {
  /// The matches of the regex engine, without an empty match that starts
  /// where the previous match ends. An engine can keep such a match
  /// (``CtyCompiledRegex``).
  static func allMatches(_ regex: any CtyCompiledRegex, in string: String)
    throws(CtyRegexError) -> [CtyRegexMatch]
  {
    var previousEnd: String.Index?
    var accepted: [CtyRegexMatch] = []
    for match in try regex.matches(in: string, limit: .max) {
      let range = match.range
      if !(range.isEmpty && range.lowerBound == previousEnd) {
        accepted.append(match)
      }
      previousEnd = range.upperBound
    }
    return accepted
  }

  /// `string` with each match of `regex` replaced by `template`, in which
  /// `$1` and `${name}` stand for the text of a capture group.
  static func replaceAll(
    _ regex: any CtyCompiledRegex, in string: String, with template: String
  ) throws(CtyRegexError) -> String {
    let scalars = string.unicodeScalars
    var result = String.UnicodeScalarView()
    var lastMatchEnd = scalars.startIndex
    for match in try allMatches(regex, in: string) {
      result.append(contentsOf: scalars[lastMatchEnd..<match.range.lowerBound])
      expand(
        into: &result, template: template, source: string, match: match,
        names: regex.captureNames)
      lastMatchEnd = match.range.upperBound
    }
    result.append(contentsOf: scalars[lastMatchEnd...])
    return String(result)
  }

  /// Appends `template` to `result`, with each `$` reference replaced by
  /// the text of its capture group in `match`.
  ///
  /// `$$` is a `$`. In `$name` the name is the longest run of letters,
  /// digits and underscores. A name of digits only is a group number, and
  /// group 0 is the whole match. A reference to a group that does not
  /// exist, or that did not match, is the empty string. A `$` that does
  /// not start a valid reference is text.
  static func expand(
    into result: inout String.UnicodeScalarView, template: String, source: String,
    match: CtyRegexMatch, names: [String?]
  ) {
    let groups = [match.range] + match.captures
    let groupNames = [nil] + names
    var template = Substring(template).unicodeScalars[...]
    while let dollar = template.firstIndex(of: "$") {
      result.append(contentsOf: template[..<dollar])
      template = template[template.index(after: dollar)...]
      if template.first == "$" {
        // Treat $$ as $.
        result.append("$")
        template = template.dropFirst()
        continue
      }
      guard let (name, number, rest) = extract(template) else {
        // Malformed; treat $ as raw text.
        result.append("$")
        continue
      }
      template = rest
      let group: Int?
      if let number {
        group = number
      } else {
        group = groupNames.firstIndex { $0 == name }
      }
      if let group, group < groups.count, let range = groups[group] {
        result.append(contentsOf: source.unicodeScalars[range])
      }
    }
    result.append(contentsOf: template)
  }

  /// Reads the name of a reference after a `$`, as `name` or `{name}`.
  /// The number is the group number if the name is one, without leading
  /// zeros and below 10^8.
  private static func extract(_ text: Substring.UnicodeScalarView)
    -> (name: String, number: Int?, rest: Substring.UnicodeScalarView)?
  {
    var rest = text
    let brace = rest.first == "{"
    if brace { rest = rest.dropFirst() }
    let name = String(rest.prefix { isNameScalar($0) })
    // Empty name is not okay.
    if name.isEmpty { return nil }
    rest = rest.dropFirst(name.unicodeScalars.count)
    if brace {
      // Missing closing brace.
      guard rest.first == "}" else { return nil }
      rest = rest.dropFirst()
    }
    var number: Int? = 0
    for byte in name.utf8 {
      guard let value = number, byte.isASCIIDigit,
        value < 100_000_000
      else {
        number = nil
        break
      }
      number = value * 10 + Int(byte - UInt8(ascii: "0"))
    }
    // Disallow leading zeros.
    if name.utf8.first == UInt8(ascii: "0") && name.utf8.count > 1 { number = nil }
    return (name, number, rest)
  }

  /// Whether the scalar is a letter, a digit or an underscore.
  private static func isNameScalar(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
      .decimalNumber:
      true
    default:
      scalar == "_"
    }
  }
}
