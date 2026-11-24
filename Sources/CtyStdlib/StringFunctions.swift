// Characters are grapheme clusters, as Swift `Character` counts them. The
// Unicode version can differ from that of go-cty. The other
// functions work on bytes and Unicode scalars (see StringSupport).

import Cty

extension CtyFunction {
  /// Returns the given string with all Unicode letters translated to
  /// their uppercase equivalents.
  ///
  /// Each scalar maps to one scalar. A letter such as "ß" with no
  /// one-scalar uppercase form stays as it is.
  public static let upper = CtyFunction(
    description:
      "Returns the given string with all Unicode letters translated to their uppercase equivalents.",
    parameters: [.init(name: "str", type: .string, accepting: .dynamicType)],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in .string(args[0].stringValue.simpleUppercased) }
  )

  /// Returns the given string with all Unicode letters translated to
  /// their lowercase equivalents.
  public static let lower = CtyFunction(
    description:
      "Returns the given string with all Unicode letters translated to their lowercase equivalents.",
    parameters: [.init(name: "str", type: .string, accepting: .dynamicType)],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in .string(args[0].stringValue.simpleLowercased) }
  )

  /// Returns the given string with all of its Unicode characters in
  /// reverse order.
  ///
  /// A character is a grapheme cluster, so a letter keeps its combining
  /// marks.
  public static let reverse = CtyFunction(
    description: "Returns the given string with all of its Unicode characters in reverse order.",
    parameters: [.init(name: "str", type: .string, accepting: .dynamicType)],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in .string(String(args[0].stringValue.reversed())) }
  )

  /// Returns the number of Unicode characters (technically: grapheme
  /// clusters) in the given string.
  ///
  /// The length of an unknown string is at least the length of its known
  /// prefix.
  public static let stringLength = CtyFunction(
    description:
      "Returns the number of Unicode characters (technically: grapheme clusters) in the given string.",
    parameters: [
      .init(name: "str", type: .string, accepting: [.unknown, .dynamicType])
    ],
    returning: .number,
    refineResult: {
      // String length is never null and never negative. (The
      // implementation can refine the lower bound more.)
      $0.excludeNull()
      $0.limitNumber(from: .inclusive(.number(0)))
    },
    implementation: { args, _ in
      if !args[0].isKnown {
        var result = CtyValue.unknown(.number)
        // The refined range of the unknown value can still constrain the
        // result.
        let range = args[0].range
        if range.type == .string, let prefix = range.stringPrefix {
          result = result.refined { $0.limitNumber(from: .inclusive(.number(prefix.count))) }
        }
        return result
      }
      return .number(args[0].stringValue.count)
    }
  )

  /// Extracts a substring from the given string.
  ///
  /// The offset and the length count characters (grapheme clusters). A
  /// negative offset counts from the end of the string. A negative length
  /// takes the rest of the string after the offset.
  ///
  /// An offset that remains negative after adding the string's length clamps
  /// to the beginning of the string. A length of zero with a negative offset
  /// takes the rest of the string.
  public static let substring = CtyFunction(
    description: "Extracts a substring from the given string.",
    parameters: [
      .init(
        name: "str", description: "The input string.", type: .string, accepting: .dynamicType),
      .init(
        name: "offset", description: "The starting offset in Unicode characters.",
        type: .number, accepting: .dynamicType),
      .init(
        name: "length", description: "The maximum length of the result in Unicode characters.",
        type: .number, accepting: .dynamicType),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let characters = Array(args[0].stringValue)
      var offset = try args[1].readInt()
      let length = try args[2].readInt()

      if offset < 0 {
        offset += characters.count
      } else if length == 0 {
        // After the error checks, a length of zero always gives the empty
        // string.
        return .string("")
      }

      var substring = characters[...]
      if offset > 0 {
        // An offset past the end gives the empty string.
        if offset > characters.count { return .string("") }
        substring = substring.dropFirst(offset)
      }

      // A length of zero is possible here only with a negative offset. It
      // takes the rest of the string.
      if length > 0 {
        substring = substring.prefix(length)
      }
      return .string(String(substring))
    }
  )

  /// Concatenates together the elements of all given lists with a
  /// delimiter, producing a single string.
  public static let join = CtyFunction(
    description:
      "Concatenates together the elements of all given lists with a delimiter, producing a single string.",
    parameters: [
      .init(
        name: "separator", description: "Delimiter to insert between the given strings.",
        type: .string)
    ],
    variadicParameter: .init(
      name: "lists", description: "One or more lists of strings to join.", type: .list(.string)),
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let separator = args[0].stringValue
      let lists = args[1...]
      if lists.isEmpty {
        throw CtyError("at least one list is required")
      }
      if !lists.allSatisfy(\.isWhollyKnown) {
        return .unknown(.string)
      }

      var items: [String] = []
      for (listIndex, list) in lists.enumerated() {
        for (elementIndex, (_, value)) in list.elements.enumerated() {
          if value.isNull {
            let message =
              lists.count > 1
              ? "element \(elementIndex) of list \(listIndex + 1) is null; cannot concatenate null values"
              : "element \(elementIndex) is null; cannot concatenate null values"
            throw CtyFunction.ArgumentError(index: listIndex + 1, message: message)
          }
          items.append(value.stringValue)
        }
      }
      return .string(items.joined(separator: separator))
    }
  )

  /// Applies a lexicographic sort to the elements of the given list.
  ///
  /// The order is the order of the UTF-8 bytes. If some elements are
  /// unknown, the result is unknown with the same length.
  public static let sort = CtyFunction(
    description: "Applies a lexicographic sort to the elements of the given list.",
    parameters: [.init(name: "list", type: .list(.string), accepting: .unknown)],
    returning: .list(.string),
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let list = args[0]
      if !list.isWhollyKnown {
        // The order is unknown until all the elements are known, but the
        // length cannot change.
        var result = CtyValue.unknown(returnType)
        if list.type.isListType {
          let range = list.range
          result = result.refined {
            $0.limitLength(to: range.minimumLength...)
            if let maximum = range.maximumLength { $0.limitLength(to: ...maximum) }
          }
        }
        return result
      }
      var strings: [String] = []
      for (index, value) in list.elements {
        if value.isNull {
          throw CtyError(
            "given list element \(index.decimalString) is null; a null string cannot be sorted")
        }
        strings.append(value.stringValue)
      }
      strings.sort { $0.utf8.lexicographicallyPrecedes($1.utf8) }
      return try .list(of: .string, strings.map { .string($0) })
    }
  )

  /// Produces a list of one or more strings by splitting the given string
  /// at all instances of a given separator substring.
  ///
  /// An empty separator splits the string into its Unicode scalars.
  public static let split = CtyFunction(
    description:
      "Produces a list of one or more strings by splitting the given string at all instances of a given separator substring.",
    parameters: [
      .init(
        name: "separator", description: "The substring that delimits the result strings.",
        type: .string),
      .init(name: "str", description: "The string to split.", type: .string),
    ],
    returning: .list(.string),
    refineResult: refineNonNull,
    implementation: { args, _ in
      let parts = args[1].stringValue.components(separatedByUTF8: args[0].stringValue)
      return try .list(of: .string, parts.map { .string($0) })
    }
  )

  /// Removes one or more newline characters from the end of the given
  /// string.
  public static let chomp = CtyFunction(
    description: "Removes one or more newline characters from the end of the given string.",
    parameters: [.init(name: "str", type: .string)],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      // Remove the match of `(?:\r\n?|\n)*\z`, which is every "\r" and
      // "\n" at the end.
      let bytes = args[0].stringValue.utf8
      let end = bytes.lastIndex { $0 != UInt8(ascii: "\r") && $0 != UInt8(ascii: "\n") }
      guard let end else { return .string("") }
      return .string(String(decoding: bytes[...end], as: UTF8.self))
    }
  )

  /// Adds a given number of spaces after each newline character in the
  /// given string.
  ///
  /// A negative number of spaces makes the call fail.
  public static let indent = CtyFunction(
    description: "Adds a given number of spaces after each newline character in the given string.",
    parameters: [
      .init(
        name: "spaces", description: "Number of spaces to add after each newline character.",
        type: .number),
      .init(name: "str", description: "The string to transform.", type: .string),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let spaces = try args[0].readInt()
      if spaces < 0 {
        throw CtyFunction.ArgumentError(
          index: 0, message: "the number of spaces must not be negative")
      }
      let pad = String(repeating: " ", count: spaces)
      return .string(args[1].stringValue.replacingUTF8("\n", with: "\n" + pad))
    }
  )

  /// Replaces one letter after each non-letter and non-digit character
  /// with its uppercase equivalent.
  public static let title = CtyFunction(
    description:
      "Replaces one letter after each non-letter and non-digit character with its uppercase equivalent.",
    parameters: [.init(name: "str", type: .string)],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in .string(args[0].stringValue.wordsCapitalized) }
  )

  /// Removes any consecutive space characters (as defined by Unicode) from
  /// the start and end of the given string.
  public static let trimSpace = CtyFunction(
    description:
      "Removes any consecutive space characters (as defined by Unicode) from the start and end of the given string.",
    parameters: [.init(name: "str", type: .string)],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in .string(args[0].stringValue.trimmingWhitespace) }
  )

  /// Removes consecutive sequences of characters in "cutset" from the
  /// start and end of the given string.
  ///
  /// The cutset is a set of Unicode scalars, so a letter with combining
  /// marks is not one character here.
  public static let trim = CtyFunction(
    description:
      "Removes consecutive sequences of characters in \"cutset\" from the start and end of the given string.",
    parameters: [
      .init(name: "str", description: "The string to trim.", type: .string),
      .init(
        name: "cutset",
        description:
          "A string containing all of the characters to trim. Each character is taken separately, so the order of characters is insignificant.",
        type: .string),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let removed = Set(args[1].stringValue.unicodeScalars)
      return .string(args[0].stringValue.trimmingScalars(where: removed.contains))
    }
  )

  /// Removes the given prefix from the start of the given string, if
  /// present.
  ///
  /// The prefix matches by bytes.
  public static let trimPrefix = CtyFunction(
    description: "Removes the given prefix from the start of the given string, if present.",
    parameters: [
      .init(name: "str", description: "The string to trim.", type: .string),
      .init(name: "prefix", description: "The prefix to remove, if present.", type: .string),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      .string(args[0].stringValue.removingPrefix(args[1].stringValue))
    }
  )

  /// Removes the given suffix from the end of the given string, if
  /// present.
  ///
  /// The suffix matches by bytes, at the end of the string.
  public static let trimSuffix = CtyFunction(
    description: "Removes the given suffix from the end of the given string, if present.",
    parameters: [
      .init(name: "str", description: "The string to trim.", type: .string),
      .init(name: "suffix", description: "The suffix to remove, if present.", type: .string),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      .string(args[0].stringValue.removingSuffix(args[1].stringValue))
    }
  )
}
