import Cty

extension CtyFunction {
  /// Replaces all instances of the given substring in the given string with
  /// the given replacement string.
  ///
  /// The substring is plain text, not a pattern.
  public static let replace = CtyFunction(
    description:
      "Replaces all instances of the given substring in the given string with the given replacement string.",
    parameters: [
      .init(name: "str", description: "The string to search within.", type: .string),
      .init(name: "substr", description: "The substring to search for.", type: .string),
      .init(
        name: "replace", description: "The new substring to replace substr with.", type: .string),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      .string(
        args[0].stringValue.replacingUTF8(args[1].stringValue, with: args[2].stringValue))
    }
  )

  /// Applies the given regular expression pattern to the given string and
  /// replaces all matches with the given replacement string.
  ///
  /// In the replacement, `$1` or `${1}` stands for the text of the first
  /// capture group. `${name}` stands for a named group, and `$$` for a
  /// `$`. This function uses ``CtySwiftRegexEngine``. For another engine, use
  /// ``regexReplace(engine:)``.
  public static let regexReplace = regexReplace(engine: CtySwiftRegexEngine())

  /// The function ``regexReplace``, with the given regex engine.
  public static func regexReplace(engine: some CtyRegexEngine) -> CtyFunction {
    CtyFunction(
      description:
        "Applies the given regular expression pattern to the given string and replaces all matches with the given replacement string.",
      parameters: [
        .init(name: "str", type: .string),
        .init(name: "pattern", type: .string),
        .init(name: "replace", type: .string),
      ],
      returning: .string,
      refineResult: refineNonNull,
      implementation: { args, _ in
        let regex = try engine.compile(args[1].stringValue)
        return .string(
          try RegexSupport.replaceAll(regex, in: args[0].stringValue, with: args[2].stringValue))
      }
    )
  }
}
