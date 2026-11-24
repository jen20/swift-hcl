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
