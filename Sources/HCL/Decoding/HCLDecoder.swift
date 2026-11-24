import Cty

/// An object that decodes configuration into Swift types.
///
/// ```swift
/// let decoder = HCLDecoder(context: HCLEvaluationContext(variables: ["env": "production"]))
/// let service = try decoder.decode(Service.self, contentsOf: "service.hcl")
/// ```
///
/// A type that decodes from a body or a file is an ``HCLDecodable`` type, or
/// a dictionary of strings to `Decodable` values for a body that has only
/// attributes.
public struct HCLDecoder: Sendable {
  /// The variables and functions of the expressions. Without a context,
  /// only constant values are allowed.
  public var context: HCLEvaluationContext?

  /// The number of levels that blocks can nest, or `nil` for the limit of
  /// the type.
  ///
  /// A block nested deeper gives an error and does not decode. With `nil`,
  /// the limit depends on the type:
  ///
  /// - If the type can contain itself through a field that is not an
  ///   ``HCLBlockList``, the limit is ``defaultMaximumBlockDepth``. The
  ///   decoded value of such a type nests as deep as the input, and the
  ///   release of a deeply nested array or optional can overflow the
  ///   stack of the thread.
  /// - Otherwise, blocks can nest to any depth.
  ///
  /// The check uses the types of the fields, not the decoded values. To
  /// allow any depth for a type that the check limits, use `Int.max`.
  public var maximumBlockDepth: Int?

  /// The depth limit for blocks of a type that contains itself through a
  /// field that is not an ``HCLBlockList``. A debug build releases a value
  /// of this depth on a thread with a stack of 512 KiB.
  public static let defaultMaximumBlockDepth = 128

  /// A decoder that evaluates expressions in the context.
  public init(context: HCLEvaluationContext? = nil, maximumBlockDepth: Int? = nil) {
    self.context = context
    self.maximumBlockDepth = maximumBlockDepth
  }

  private var state: HCLTyped.DecodingState {
    HCLTyped.DecodingState(context: context, maximumBlockDepth: maximumBlockDepth)
  }

  // MARK: Bodies and expressions

  /// Decodes a body into a value of the type.
  ///
  /// Decoding decodes every field of the type and collects all the
  /// diagnostics. If they have no errors, it makes the value with
  /// ``HCLDecodable/init(from:)``.
  ///
  /// - Precondition: The field list of the type and of every type that it
  ///   can contain is valid.
  /// - Returns: The value and the diagnostics. The value is `nil` if and
  ///   only if the diagnostics have errors.
  public func decode<T: HCLDecodable>(
    _ type: T.Type, from body: any HCLBody
  ) -> HCLResult<T?> {
    var state = state
    if state.maximumBlockDepth == nil && HCLTyped.containsItselfRecursively(type) {
      state.maximumBlockDepth = Self.defaultMaximumBlockDepth
    }
    return HCLTyped.decodeBody(body, block: nil, state: state).run()
  }

  /// Decodes the attributes of a body into a dictionary. The body cannot
  /// have blocks.
  ///
  /// - Returns: The values and the diagnostics. The dictionary is `nil` if
  ///   and only if the diagnostics have errors.
  public func decode<V: Decodable & SendableMetatype>(
    _ type: [String: V].Type, from body: any HCLBody
  ) -> HCLResult<[String: V]?> {
    HCLTyped.bodyDecoding(type)(body, state).run()
  }

  /// Evaluates an expression and decodes its value.
  ///
  /// The value is first converted to the type that `CtyType.implied(by:)`
  /// gives for the Swift type.
  ///
  /// - Returns: The value and the diagnostics. The value is `nil` if and
  ///   only if the diagnostics have errors, for example because the value
  ///   does not fit the type.
  public func decode<V: Decodable>(
    _ type: V.Type, from expression: any HCLExpression
  ) -> HCLResult<V?> {
    let (value, diagnostics) = HCLTyped.decodedValue(expression, context: context, as: type).pair
    return HCLResult(diagnostics.hasErrors ? nil : value, diagnostics: diagnostics)
  }

  // MARK: Files

  /// Parses source code and decodes it into a value of the type.
  ///
  /// - Parameters:
  ///   - type: The type to decode.
  ///   - source: The source code, in UTF-8.
  ///   - filename: The name of the file in diagnostics. Its suffix, in any
  ///     case, selects the syntax: `.hcl` for the native syntax and `.json`
  ///     for the JSON syntax.
  /// - Throws: An ``HCLDecodingError`` if there are errors. Warnings alone
  ///   are not reported.
  public func decode<T: HCLDecodable>(
    _ type: T.Type, from source: [UInt8], filename: String
  ) throws(HCLDecodingError) -> T {
    try load {
      $0.parse(source, filename: filename)
    } decode: {
      decode(type, from: $0)
    }
  }

  /// Parses source code and decodes it into a value of the type.
  ///
  /// - Parameters:
  ///   - type: The type to decode.
  ///   - source: The source code.
  ///   - filename: The name of the file. Its extension selects the syntax.
  /// - Throws: An ``HCLDecodingError`` with the diagnostics and the files,
  ///   if there is an error.
  public func decode<T: HCLDecodable>(
    _ type: T.Type, from source: String, filename: String
  ) throws(HCLDecodingError) -> T {
    try decode(type, from: Array(source.utf8), filename: filename)
  }

  /// Parses source code and decodes its attributes into a dictionary. The
  /// source cannot have blocks.
  ///
  /// - Parameters:
  ///   - type: The type to decode.
  ///   - source: The source code.
  ///   - filename: The name of the file. Its extension selects the syntax.
  /// - Throws: An ``HCLDecodingError`` with the diagnostics and the files,
  ///   if there is an error.
  public func decode<V: Decodable & SendableMetatype>(
    _ type: [String: V].Type, from source: [UInt8], filename: String
  ) throws(HCLDecodingError) -> [String: V] {
    try load {
      $0.parse(source, filename: filename)
    } decode: {
      decode(type, from: $0)
    }
  }

  /// Reads the file at the path and decodes it into a value of the type.
  ///
  /// The suffix of the path, in any case, selects the syntax: `.hcl` for
  /// the native syntax and `.json` for the JSON syntax.
  ///
  /// - Throws: An ``HCLDecodingError`` if there are errors. Warnings alone
  ///   are not reported.
  public func decode<T: HCLDecodable>(
    _ type: T.Type, contentsOf path: String
  ) throws(HCLDecodingError) -> T {
    try load {
      $0.parse(contentsOf: path)
    } decode: {
      decode(type, from: $0)
    }
  }

  /// Reads the file at the path and decodes its attributes into a
  /// dictionary. The file cannot have blocks.
  ///
  /// - Throws: An ``HCLDecodingError`` with the diagnostics and the files,
  ///   if there is an error.
  public func decode<V: Decodable & SendableMetatype>(
    _ type: [String: V].Type, contentsOf path: String
  ) throws(HCLDecodingError) -> [String: V] {
    try load {
      $0.parse(contentsOf: path)
    } decode: {
      decode(type, from: $0)
    }
  }

  /// Parses a file with a new parser, then decodes its body. It throws
  /// the diagnostics of the parse if they have errors, else those of the
  /// decode if they have errors, with the files of the parser.
  private func load<V>(
    _ parse: (inout HCLParser) -> HCLResult<HCLFile?>,
    decode: (any HCLBody) -> HCLResult<V?>
  ) throws(HCLDecodingError) -> V {
    var parser = HCLParser()
    let parsed = parse(&parser)
    guard let file = parsed.value, !parsed.diagnostics.hasErrors else {
      throw HCLDecodingError(diagnostics: parsed.diagnostics, files: parser.files)
    }
    let decoded = decode(file.body)
    guard let value = decoded.value, !decoded.diagnostics.hasErrors else {
      throw HCLDecodingError(diagnostics: decoded.diagnostics, files: parser.files)
    }
    return value
  }
}

/// The error of an ``HCLDecoder`` that parses and decodes a file.
///
/// Give the files to a diagnostic writer, such as
/// ``HCLDiagnosticTextWriter``, to show each diagnostic with its source
/// code.
public struct HCLDecodingError: Error, Sendable, CustomStringConvertible {
  /// The errors, and the warnings with them.
  public var diagnostics: HCLDiagnostics

  /// The files that were parsed, by filename. A file that could not be
  /// read, or whose suffix selects no syntax, is not here.
  public var files: [String: HCLFile]

  /// An error with the diagnostics and the files that they refer to.
  public init(diagnostics: HCLDiagnostics, files: [String: HCLFile]) {
    self.diagnostics = diagnostics
    self.files = files
  }

  /// The diagnostics, as text with no source code.
  public var description: String { diagnostics.description }
}
