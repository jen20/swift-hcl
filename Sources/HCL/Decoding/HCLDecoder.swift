import Cty

/// An object that decodes configuration into Swift types.
///
/// ```swift
/// let decoder = HCLDecoder(context: HCLEvaluationContext(variables: ["env": "production"]))
/// let service = try decoder.decode(Service.self, from: file.body).get()
/// ```
///
/// A type that decodes from a body is an ``HCLDecodable`` type, or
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
}
