// The default regex engine.

import Synchronization

/// The default regex engine. It compiles each pattern with Swift `Regex`
/// and matches on Unicode scalars.
///
/// `\b`, `\d`, `\s` and `\w` are ASCII only, as in RE2. Swift `Regex`
/// syntax and matching rules are close to RE2, but not the same, so
/// some patterns give other results than in the Go version of HCL. These are some of the
/// differences:
///
/// - Swift accepts features that RE2 rejects, such as backreferences,
///   lookaround assertions, atomic groups and possessive quantifiers.
/// - Swift rejects some RE2 syntax, such as `\pL` (write `\p{L}`).
/// - Swift reads `a{,3}` as a repetition. RE2 reads it as text.
/// - `\s` also matches U+000B. In RE2 it does not.
/// - Case-insensitive matching uses Swift's rules, not RE2 simple case
///   folding.
/// - The messages of errors are Swift's.
public struct CtySwiftRegexEngine: CtyRegexEngine {
  /// The default regex engine.
  public init() {}

  /// Compiles a pattern with Swift `Regex`.
  public func compile(_ pattern: String) throws(CtyRegexError) -> some CtyCompiledRegex {
    let regex: Regex<AnyRegexOutput>
    do {
      regex = try Regex(pattern)
        .matchingSemantics(.unicodeScalar)
        .wordBoundaryKind(.simple)
        .asciiOnlyWordCharacters()
        .asciiOnlyDigits()
        .asciiOnlyWhitespace()
    } catch {
      throw CtyRegexError(.invalidPattern, "\(error)")
    }
    // Swift gives the names of the capture groups only in a match. The
    // empty first alternative of the probe matches the empty string, and
    // its match has every group of the pattern.
    let names: [String?]
    do {
      guard let match = try Regex("|" + pattern).firstMatch(in: "") else {
        throw CtyRegexError(.unsupported, "cannot find the capture groups of \(pattern)")
      }
      names = match.output.dropFirst().map(\.name)
      // The first match builds the matching program, which can also find
      // features that this Swift runtime does not support.
      _ = try regex.firstMatch(in: "")
    } catch {
      throw CtyRegexError(.unsupported, "Swift Regex cannot run \(pattern): \(error)")
    }
    return SwiftCompiledRegex(captureNames: names, box: RegexBox(regex))
  }
}

/// Holds a `Regex<AnyRegexOutput>`, which is not `Sendable`.
///
/// A mutex guards the regex, so two tasks that share a compiled regex
/// match one after the other.
private final class RegexBox: Sendable {
  let regex: Mutex<Regex<AnyRegexOutput>>

  init(_ regex: sending Regex<AnyRegexOutput>) {
    self.regex = Mutex(regex)
  }
}

private struct SwiftCompiledRegex: CtyCompiledRegex {
  let captureNames: [String?]
  let box: RegexBox

  func matches(in string: String, limit: Int) throws(CtyRegexError)
    -> [CtyRegexMatch]
  {
    guard limit > 0 else { return [] }
    do {
      return try box.regex.withLock { regex in
        if limit == 1 {
          return try regex.firstMatch(in: string).map { [convert($0)] } ?? []
        }
        // `String.matches(of:)` searches each match against the whole
        // string, so anchors and `\b` see the text before it.
        return string.matches(of: regex).prefix(limit).map(convert)
      }
    } catch {
      throw CtyRegexError(.matchFailed, "\(error)")
    }
  }

  private func convert(_ match: Regex<AnyRegexOutput>.Match) -> CtyRegexMatch {
    let output = match.output
    let captures = captureNames.indices.map { index in
      index + 1 < output.count ? output[index + 1].range : nil
    }
    return CtyRegexMatch(range: match.range, captures: captures)
  }
}
