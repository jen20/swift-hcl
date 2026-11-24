import Cty

extension HCLJSON {
  /// Parses the source as JSON, and gives a file for the HCL
  /// configuration in it.
  ///
  /// It is not a general JSON parser. It reads only the profile of JSON
  /// that expresses HCL configuration. The root value must be an object or
  /// an array of objects.
  ///
  /// The file is valid only if the diagnostics have no errors. Otherwise
  /// it has the part of the data that could be parsed, which may be none.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseConfiguration(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<HCLFile> {
    var (tree, root, diagnostics) = parseFileContent(source, filename: filename, start: start)

    switch root {
    case .object, .array:
      break
    default:
      diagnostics.append(
        .error(
          "Root value must be object",
          detail:
            "The root value in a JSON-based configuration must be either a JSON object or a JSON array of objects.",
          subject: root.startRange))

      // The error is reported, so the body is an empty placeholder, which
      // gives no second error in more general terms.
      let fakeRange = HCLRange(filename: filename, start: .initial, end: .initial)
      root = .object(
        ObjectValue(
          attributes: [], range: fakeRange, openRange: fakeRange, closeRange: HCLRange.unknown))
    }

    return HCLResult(
      HCLFile(body: Body(tree: tree, value: root), bytes: source), diagnostics: diagnostics)
  }

  /// Parses the source as one JSON expression.
  ///
  /// The value of an object whose key is a template with a marked value
  /// has the marks of the key, as an object of the native syntax does.
  ///
  /// - Parameters:
  ///   - source: The source code.
  ///   - filename: The name of the file, for the ranges of the diagnostics.
  ///   - start: The position of the first byte. Give one if the source is a
  ///     part of a larger file.
  public static func parseExpression(
    _ source: [UInt8], filename: String, start: HCLPosition = .initial
  ) -> HCLResult<any HCLExpression> {
    let (tree, root, diagnostics) = parseFileContent(source, filename: filename, start: start)
    return HCLResult(Expression(tree: tree, source: root), diagnostics: diagnostics)
  }
}
