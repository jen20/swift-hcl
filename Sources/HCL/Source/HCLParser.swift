import Cty

/// A syntax of configuration files.
public enum HCLFileSyntax: Hashable, Sendable {
  /// The native syntax, which ``HCLSyntax`` parses.
  case native

  /// The JSON syntax, which ``HCLJSON`` parses.
  case json
}

/// A parser that keeps the files that it parsed, by filename.
///
/// Use it to load many files and keep them for diagnostics. ``HCLDecoder``
/// loads one file into a Swift type in one call.
///
/// Each call parses the source that it is given, and gives the diagnostics
/// of that source. The file takes the place of an earlier file with the same
/// name, also if it has errors. If there is nothing to parse, because a file
/// cannot be read or a filename selects no syntax, the parser keeps the last
/// file that it parsed for the name.
public struct HCLParser: Sendable {
  /// The last file that the parser parsed or was given for each filename.
  public private(set) var files: [String: HCLFile] = [:]

  /// A parser with no files.
  public init() {}

  /// Parses the source, which is the content of the file with the name.
  ///
  /// - Parameters:
  ///   - source: The bytes of the source.
  ///   - filename: The name of the file, for the ranges and as its key in
  ///     ``files``.
  ///   - syntax: The syntax of the source.
  public mutating func parse(
    _ source: [UInt8], filename: String, as syntax: HCLFileSyntax
  ) -> HCLResult<HCLFile> {
    let result = syntax.parse(source, filename: filename)
    files[filename] = result.value
    return result
  }

  /// Parses the source, which is the content of the file with the name.
  ///
  /// The extension of the filename selects the syntax, in any case: `.hcl`
  /// for the native syntax and `.json` for the JSON syntax.
  ///
  /// If the extension selects no syntax, the file is `nil` and the
  /// diagnostics have an error with no subject. ``files`` does not change.
  public mutating func parse(
    _ source: [UInt8], filename: String
  ) -> HCLResult<HCLFile?> {
    do {
      let syntax = try HCLFileSyntax(filename: filename)
      return parse(source, filename: filename, as: syntax).map(Optional.some)
    } catch {
      return HCLResult(nil, diagnostics: error)
    }
  }

  /// Reads the file at the path and parses it. Each call reads the file
  /// again.
  ///
  /// If the file cannot be read, or the extension of the path selects no
  /// syntax, the file is `nil` and the diagnostics have an error with no
  /// subject. ``files`` does not change, so it keeps the last file that was
  /// parsed for the path.
  ///
  /// - Parameters:
  ///   - path: The path of the file, which is also its key in ``files``.
  ///   - syntax: The syntax of the file. If it is `nil`, the extension of
  ///     the path selects it, as in `parse(_:filename:)`.
  public mutating func parse(
    contentsOf path: String, as syntax: HCLFileSyntax? = nil
  ) -> HCLResult<HCLFile?> {
    do {
      let source = try readConfigurationFile(path)
      let syntax = if let syntax { syntax } else { try HCLFileSyntax(filename: path) }
      return parse(source, filename: path, as: syntax).map(Optional.some)
    } catch {
      return HCLResult(nil, diagnostics: error)
    }
  }

  /// Keeps a file that was parsed in some other way, in place of any file
  /// with the same name.
  public mutating func add(_ file: HCLFile, filename: String) {
    files[filename] = file
  }
}

extension HCLFileSyntax {
  /// The syntax that the extension of the filename selects, in any case,
  /// or a thrown error diagnostic if it selects none.
  init(filename: String) throws(HCLDiagnostics) {
    switch Self.simpleLowercase(Self.fileExtension(filename)) {
    case ".hcl":
      self = .native
    case ".json":
      self = .json
    case let suffix:
      throw [
        .error(
          "Unsupported file format",
          detail:
            "Cannot read from \(filename): unrecognized file format suffix \(quoteString(suffix))."
        )
      ]
    }
  }

  /// Parses the source in the syntax.
  func parse(_ source: [UInt8], filename: String) -> HCLResult<HCLFile> {
    switch self {
    case .native: HCLSyntax.parseConfiguration(source, filename: filename)
    case .json: HCLJSON.parseConfiguration(source, filename: filename)
    }
  }

  /// The extension of the last element of the path, from its last dot. It
  /// is empty if the last element has no dot.
  private static func fileExtension(_ path: String) -> Substring {
    let name = path.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false).last!
    return name.lastIndex(of: UInt8(ascii: ".")).map { path[$0...] } ?? ""
  }

  /// The string in lowercase: each scalar by its simple mapping. The first
  /// scalar of the full mapping is the simple mapping, as a full mapping
  /// to more than one scalar starts with the simple mapping.
  private static func simpleLowercase(_ string: Substring) -> String {
    var result = String.UnicodeScalarView()
    for scalar in string.unicodeScalars {
      result.append(scalar.properties.lowercaseMapping.unicodeScalars.first ?? scalar)
    }
    return String(result)
  }
}
