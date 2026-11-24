// The regex engine protocol. The functions regex, regexall and
// regex_replace take a regex engine.

/// The implementation that the cty standard library uses to match
/// regular expressions.
///
/// Patterns use RE2 syntax and semantics. ``CtySwiftRegexEngine`` is the
/// default and is close to RE2 but not exact. A caller that needs
/// another engine builds the regex functions with it, through
/// ``Cty/CtyFunction/regex(engine:)``, ``Cty/CtyFunction/regexAll(engine:)`` and
/// ``Cty/CtyFunction/regexReplace(engine:)``.
///
/// An engine must be safe to share between tasks.
public protocol CtyRegexEngine: Sendable {
  /// The compiled form of a pattern.
  associatedtype CompiledRegex: CtyCompiledRegex

  /// Compiles `pattern`.
  ///
  /// - Throws: ``CtyRegexError`` with kind ``CtyRegexError/Kind/invalidPattern``
  ///   if the pattern is not valid, or ``CtyRegexError/Kind/unsupported``
  ///   if the pattern is valid but this engine cannot run it.
  func compile(_ pattern: String) throws(CtyRegexError) -> CompiledRegex
}

/// A compiled regular expression, ready to match strings.
public protocol CtyCompiledRegex: Sendable {
  /// The name of each capture group, in the order of their opening
  /// parentheses, or `nil` for a group without a name. The whole match
  /// is not in the list.
  var captureNames: [String?] { get }

  /// Up to `limit` matches in `string`, from left to right, without
  /// overlaps.
  ///
  /// The search for the next match starts at the end of the previous
  /// match, or one Unicode scalar after it if the previous match is
  /// empty. Each match sees the whole string, so anchors and `\b`
  /// behave as they do for the first match. An engine can leave out an
  /// empty match that starts at the end of the previous match, or keep
  /// it. The cty functions leave it out.
  ///
  /// - Throws: ``CtyRegexError`` with kind ``CtyRegexError/Kind/matchFailed``
  ///   if the engine stops before it has an answer.
  func matches(in string: String, limit: Int) throws(CtyRegexError) -> [CtyRegexMatch]
}

/// One match of a regular expression.
public struct CtyRegexMatch: Sendable, Hashable {
  /// The part of the input that the whole pattern matched.
  public let range: Range<String.Index>

  /// The range of each capture group, in the order of their opening
  /// parentheses. Group 1 is at index 0. A group that did not take part
  /// in the match is `nil`.
  public let captures: [Range<String.Index>?]

  /// A match with the given ranges.
  public init(range: Range<String.Index>, captures: [Range<String.Index>?]) {
    self.range = range
    self.captures = captures
  }
}

/// An error from compiling or running a regular expression.
public struct CtyRegexError: Error, Sendable, Hashable, CustomStringConvertible {
  /// What went wrong.
  public enum Kind: Sendable, Hashable {
    /// The pattern is not valid.
    case invalidPattern
    /// The pattern is valid, but this engine cannot compile or run it.
    case unsupported
    /// Matching stopped before it had an answer.
    case matchFailed
  }

  /// What went wrong.
  public let kind: Kind

  /// A description of the problem, for people.
  public let message: String

  /// An error of the given kind, with the given message.
  public init(_ kind: Kind, _ message: String) {
    self.kind = kind
    self.message = message
  }

  /// The message.
  public var description: String { message }
}

extension CtyCompiledRegex {
  /// The leftmost match in `string`, or `nil` if there is none.
  public func firstMatch(in string: String) throws(CtyRegexError) -> CtyRegexMatch? {
    try matches(in: string, limit: 1).first
  }
}
