extension HCLSyntax {
  /// Parses the source as a whole configuration file.
  ///
  /// If the diagnostics have errors, the body is likely to be incomplete.
  /// The body of the file is a ``Body``, which a caller can cast to for the
  /// whole syntax tree. Most callers should use the ``HCLBody`` methods,
  /// which also work for other syntaxes such as JSON.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseConfiguration(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLFile> {
    var (tokens, diagnostics) = lexConfiguration(source, filename: filename, start: start).pair
    let parser = Parser(Peeker(tokens, includeComments: false))
    let (body, parseDiagnostics) = parser.parseBody(.endOfFile).run().pair
    diagnostics.append(contentsOf: parseDiagnostics)

    // A bug in the parser's use of the newlines stack would cause confusing
    // errors later, so fail fast.
    parser.peeker.assertInitialNewlineMode()

    return HCLResult(
      HCLFile(body: body, bytes: source),
      diagnostics: diagnostics)
  }

  /// Parses the source as one expression.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseExpression(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<any Expression> {
    var (tokens, diagnostics) = lexConfiguration(source, filename: filename, start: start).pair
    let parser = Parser(Peeker(tokens, includeComments: false))

    // A bare expression ignores newlines, as if it were in parentheses.
    parser.pushIncludeNewlines(false)

    let (expression, parseDiagnostics) = parser.parseExpression().run().pair
    diagnostics.append(contentsOf: parseDiagnostics)

    let next = parser.peek()
    if next.type != .endOfFile && !parser.recovery {
      diagnostics.append(
        .error(
          "Extra characters after expression",
          detail:
            "An expression was successfully parsed, but extra characters were found after it.",
          subject: next.range))
    }

    parser.popIncludeNewlines()
    parser.peeker.assertInitialNewlineMode()

    return HCLResult(expression, diagnostics: diagnostics)
  }

  /// Parses the source as a standalone template, such as the contents of
  /// a template file.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseTemplate(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<any Expression> {
    var (tokens, diagnostics) = lexTemplate(source, filename: filename, start: start).pair
    let parser = Parser(Peeker(tokens, includeComments: false))
    let (expression, parseDiagnostics) = parser.parseTemplate().run().pair
    diagnostics.append(contentsOf: parseDiagnostics)

    // A bug in the parser's use of the newlines stack would cause confusing
    // errors later, so fail fast.
    parser.peeker.assertInitialNewlineMode()

    return HCLResult(expression, diagnostics: diagnostics)
  }

  /// Parses the source as one absolute traversal.
  ///
  /// A traversal is more limited than an expression: it has only attribute
  /// and index steps on a variable. A traversal can refer to an object
  /// without evaluation. The result is `nil` if the source does not start
  /// with the name of a variable.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseAbsoluteTraversal(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLTraversal?> {
    parseTraversal(source, filename: filename, start: start) { $0.parseTraversalAbs() }
  }

  /// Like `parseAbsoluteTraversal(_:filename:start:)`, but splats in
  /// brackets (`[*]`) are allowed, so the result can be a traversal
  /// pattern.
  ///
  /// A traversal pattern cannot be evaluated with
  /// ``HCLTraversal/evaluate(in:)``. The caller must handle it, as in static
  /// analysis. ``HCLTraversal/isPattern`` tells a pattern from a
  /// traversal.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseAbsoluteTraversalPattern(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLTraversal?> {
    parseTraversal(source, filename: filename, start: start) { $0.parseTraversalAbsPattern() }
  }

  private static func parseTraversal(
    _ source: [UInt8], filename: String, start: HCLPosition,
    _ parse: (Parser) -> HCLResult<HCLTraversal?>
  ) -> HCLResult<HCLTraversal?> {
    var (tokens, diagnostics) = lexConfiguration(source, filename: filename, start: start).pair
    let parser = Parser(Peeker(tokens, includeComments: false))

    // A bare traversal ignores newlines, as if it were in parentheses.
    parser.pushIncludeNewlines(false)

    let (traversal, parseDiagnostics) = parse(parser).pair
    diagnostics.append(contentsOf: parseDiagnostics)

    parser.popIncludeNewlines()
    parser.peeker.assertInitialNewlineMode()

    return HCLResult(traversal, diagnostics: diagnostics)
  }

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
