extension HCLSyntax {
  /// The tokens of the source as a whole configuration file, or as one
  /// expression, which has the same tokens.
  ///
  /// The lexer checks only a little, so the diagnostics can report bad
  /// character encodings or characters that are not allowed. A parse is
  /// needed to find all syntax errors.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func lexConfiguration(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<[Token]> {
    let tokens = scanTokens(source, filename: filename, start: start, mode: .normal)
    return HCLResult(tokens, diagnostics: checkInvalidTokens(tokens))
  }

  /// The tokens of the source as one template.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func lexTemplate(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<[Token]> {
    let tokens = scanTokens(source, filename: filename, start: start, mode: .template)
    return HCLResult(tokens, diagnostics: checkInvalidTokens(tokens))
  }

  /// Whether the string is a valid identifier in a native syntax
  /// expression, and so a name that the attribute or variable syntax can
  /// refer to.
  public static func isValidIdentifier(_ string: String) -> Bool {
    let tokens = scanTokens(
      Array(string.utf8), filename: "", start: .initial, mode: .identifierOnly)
    // The scanner skips a leading byte order mark when reading a file.
    // An identifier must consume the entire string.
    return tokens.count == 2 && tokens[0].type == .identifier
      && tokens[0].bytes.count == string.utf8.count && tokens[1].type == .endOfFile
  }
}
