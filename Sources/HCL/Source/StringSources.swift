// The entry points of the parsers for source in a string.

extension HCLSyntax {
  /// Parses the source as a whole configuration file.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseConfiguration(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLFile> {
    parseConfiguration(Array(source.utf8), filename: filename, start: start)
  }

  /// Parses the source as one expression.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseExpression(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<any Expression> {
    parseExpression(Array(source.utf8), filename: filename, start: start)
  }

  /// Parses the source as a standalone template, such as the contents of
  /// a template file.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseTemplate(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<any Expression> {
    parseTemplate(Array(source.utf8), filename: filename, start: start)
  }

  /// Parses the source as one absolute traversal, such as `a.b[0]`.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseAbsoluteTraversal(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLTraversal?> {
    parseAbsoluteTraversal(Array(source.utf8), filename: filename, start: start)
  }

  /// Parses the source as one absolute traversal that can have splats, such
  /// as `a[*].b`.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseAbsoluteTraversalPattern(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLTraversal?> {
    parseAbsoluteTraversalPattern(Array(source.utf8), filename: filename, start: start)
  }
}

extension HCLJSON {
  /// Parses the source as JSON, and gives a file for the HCL
  /// configuration in it.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseConfiguration(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLFile> {
    parseConfiguration(Array(source.utf8), filename: filename, start: start)
  }

  /// Parses the source as one JSON expression.
  ///
  /// It is like the function that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseExpression(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<any HCLExpression> {
    parseExpression(Array(source.utf8), filename: filename, start: start)
  }
}

extension HCLParser {
  /// Parses the source, which is the content of the file with the name.
  ///
  /// It is like the method that takes the bytes of the source.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - syntax: The syntax of the source.
  public mutating func parse(
    _ source: String, filename: String, as syntax: HCLFileSyntax
  ) -> HCLResult<HCLFile> {
    parse(Array(source.utf8), filename: filename, as: syntax)
  }

  /// Parses the source, which is the content of the file with the name, in
  /// the syntax that the extension of the filename selects.
  ///
  /// It is like the method that takes the bytes of the source.
  public mutating func parse(_ source: String, filename: String) -> HCLResult<HCLFile?> {
    parse(Array(source.utf8), filename: filename)
  }
}
