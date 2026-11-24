import HCL

extension HCLWrite {
  /// Parses the source as a whole configuration file, into a tree that
  /// can make changes to the source before it is written out again.
  ///
  /// If the diagnostics have errors, there is no file.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseConfiguration(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<File?> {
    parse(source, filename: filename, start: start)
  }

  /// Parses the source as one expression.
  ///
  /// If the diagnostics have errors, there is no expression.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseExpression(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<Expression?> {
    parseExpr(source, filename: filename, start: start)
  }

  /// Changes the spaces in the source to the canonical layout.
  ///
  /// It works on the tokens and makes no tree, so it costs less than a
  /// format through the tree when nothing else changes. It ignores syntax
  /// errors, so it works on partial source, though the result can then be
  /// strange.
  public static func format(_ source: [UInt8]) -> [UInt8] {
    var tokens = lexConfiguration(source)
    format(&tokens)
    return tokens.bytes
  }

  /// Changes the spaces in the source to the canonical layout.
  ///
  /// It ignores syntax errors, as ``format(_:)-([UInt8])`` does.
  public static func format(_ source: String) -> String {
    String(decoding: format(Array(source.utf8)), as: UTF8.self)
  }

  /// Parses the source as a whole configuration file.
  ///
  /// If the diagnostics have errors, there is no file.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseConfiguration(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<File?> {
    parse(Array(source.utf8), filename: filename, start: start)
  }

  /// Parses the source as one expression.
  ///
  /// If the diagnostics have errors, there is no expression.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseExpression(
    _ source: String, filename: String, start: HCLPosition = .initial
  ) -> HCLResult<Expression?> {
    parseExpr(Array(source.utf8), filename: filename, start: start)
  }
}
