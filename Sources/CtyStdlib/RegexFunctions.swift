// These functions call a regex engine, and the constants use the
// default engine.

import Cty

extension CtyFunction {
  /// Applies the given regular expression pattern to the given string and
  /// returns information about a single match, or raises an error if there
  /// is no match.
  ///
  /// The return type depends on the capture groups in the pattern:
  ///
  /// - With no capture groups, the result is the string that the whole
  ///   pattern matched.
  /// - If all of the capture groups are named, the result is an object
  ///   whose keys are the names of the groups, and whose values are their
  ///   matches, or null for a group inside another group that did not
  ///   match.
  /// - If none of the capture groups are named, the result is a tuple of
  ///   the matches of the groups in order, with null for a group inside
  ///   another group that did not match.
  /// - A pattern with both named and unnamed capture groups is not valid.
  ///
  /// To test for a match, call ``regexAll`` and check that the result is
  /// not empty. This function uses ``CtySwiftRegexEngine``. For another
  /// engine, use ``regex(engine:)``.
  public static let regex = regex(engine: CtySwiftRegexEngine())

  /// The function ``regex``, with the given regex engine.
  public static func regex(engine: some CtyRegexEngine) -> CtyFunction {
    CtyFunction(
      description:
        "Applies the given regular expression pattern to the given string and returns information about a single match, or raises an error if there is no match.",
      parameters: patternAndString,
      returning: { args in
        if !args[0].isKnown {
          // The result type depends on the pattern.
          return .dynamic
        }
        do {
          return try regexPatternResultType(args[0].stringValue, engine: engine)
        } catch {
          throw CtyFunction.ArgumentError(index: 0, error)
        }
      },
      refineResult: refineNonNull,
      implementation: { args, returnType in
        if returnType == .dynamic {
          return .dynamic
        }
        let regex = try compile(args[0].stringValue, engine: engine)
        let string = args[1].stringValue
        guard let match = try regex.firstMatch(in: string) else {
          throw CtyError("pattern did not match any part of the given string")
        }
        return try regexPatternResult(regex, string, match, returnType)
      }
    )
  }

  /// Applies the given regular expression pattern to the given string and
  /// returns a list of information about all non-overlapping matches, or
  /// an empty list if there are no matches.
  ///
  /// The result is always a list. Its element type comes from the pattern,
  /// as the return type of ``regex`` does. This function uses
  /// ``CtySwiftRegexEngine``. For another engine, use ``regexAll(engine:)``.
  public static let regexAll = regexAll(engine: CtySwiftRegexEngine())

  /// The function ``regexAll``, with the given regex engine.
  public static func regexAll(engine: some CtyRegexEngine) -> CtyFunction {
    CtyFunction(
      description:
        "Applies the given regular expression pattern to the given string and returns a list of information about all non-overlapping matches, or an empty list if there are no matches.",
      parameters: patternAndString,
      returning: { args in
        if !args[0].isKnown {
          // The result is a list, and the pattern gives its element type.
          return .list(.dynamic)
        }
        do {
          return .list(try regexPatternResultType(args[0].stringValue, engine: engine))
        } catch {
          throw CtyFunction.ArgumentError(index: 0, error)
        }
      },
      refineResult: refineNonNull,
      implementation: { args, returnType in
        let elementType = returnType.elementType
        if elementType == .dynamic {
          return .dynamic
        }
        let regex = try compile(args[0].stringValue, engine: engine)
        let string = args[1].stringValue
        let matches = try RegexSupport.allMatches(regex, in: string)
        return try .list(
          of: elementType,
          try matches.map { try regexPatternResult(regex, string, $0, elementType) })
      }
    )
  }

  private static let patternAndString: [CtyFunction.Parameter] = [
    .init(name: "pattern", type: .string),
    .init(name: "string", type: .string),
  ]

  /// Compiles a pattern that the type function has already checked.
  private static func compile(_ pattern: String, engine: some CtyRegexEngine) throws
    -> any CtyCompiledRegex
  {
    do {
      return try engine.compile(pattern)
    } catch {
      throw CtyFunction.ArgumentError(index: 0, message: "error parsing pattern: \(error)")
    }
  }

  /// The structural type that represents the capture groups of `pattern`.
  ///
  /// Throws if the pattern does not compile, or if it has both named and
  /// unnamed capture groups.
  private static func regexPatternResultType(_ pattern: String, engine: some CtyRegexEngine)
    throws -> CtyType
  {
    let regex: any CtyCompiledRegex
    do {
      regex = try engine.compile(pattern)
    } catch let error where error.kind == .invalidPattern {
      throw CtyError("invalid regexp pattern: \(error)")
    } catch {
      throw CtyError("error parsing pattern: \(error)")
    }

    let names = regex.captureNames.compactMap(\.self)
    let unnamed = regex.captureNames.count - names.count
    switch (unnamed, names.count) {
    case (0, 0):
      return .string
    case (1..., 1...):
      throw CtyError("invalid regexp pattern: cannot mix both named and unnamed capture groups")
    case (1..., _):
      return .tuple(Array(repeating: .string, count: unnamed))
    default:
      return .object(Dictionary(names.map { ($0, CtyType.string) }) { first, _ in first })
    }
  }

  /// The value of one match, of the type from `regexPatternResultType`.
  private static func regexPatternResult(
    _ regex: any CtyCompiledRegex, _ string: String, _ match: CtyRegexMatch, _ returnType: CtyType
  ) throws -> CtyValue {
    func text(_ range: Range<String.Index>?) -> CtyValue {
      // The group is inside a group that did not match.
      guard let range else { return .null(.string) }
      return .string(String(string.unicodeScalars[range]))
    }
    if returnType == .string {
      return text(match.range)
    } else if returnType.isTupleType {
      return .tuple(match.captures.map(text))
    } else if returnType.isObjectType {
      var values: [String: CtyValue] = [:]
      for (name, range) in zip(regex.captureNames, match.captures) {
        if let name { values[name] = text(range) }
      }
      return .object(values)
    }
    preconditionFailure("the return type of a regexp function is \(returnType.friendlyName)")
  }
}
