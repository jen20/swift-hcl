import Cty

/// An extension that lets custom static analysis of an expression take the
/// place of its evaluation, where a caller decodes an expression to a value
/// of a type that it gives.
///
/// The arguments of function calls in the native syntax support it, for a
/// parameter whose type is a capsule type that implements
/// ``customExpressionDecoder``.
public enum HCLCustomDecode {
  /// The type of ``customExpressionDecoder``.
  public enum ExtensionKey: Hashable, Sendable {
    /// The key of the extension data of a custom expression decoder.
    case customExpressionDecoder
  }

  /// The key of the extension data of a capsule type whose values come
  /// from static analysis of an expression, not from its evaluation.
  ///
  /// A capsule type that knows the key must give a non-nil
  /// ``DecoderFunction`` for it from
  /// `CtyCapsuleOperations.extensionData`.
  ///
  /// Only some places support it: the arguments of function calls in the
  /// native syntax, and extensions that say so in their documentation.
  public static let customExpressionDecoder = ExtensionKey.customExpressionDecoder

  /// The function that a capsule type gives for
  /// ``customExpressionDecoder``.
  ///
  /// If it gives no error diagnostics, the value must be of the capsule
  /// type that gave the function. If the errors leave no value to give, the
  /// value is `nil`.
  public typealias DecoderFunction =
    @Sendable (_ expression: any HCLExpression, _ context: HCLEvaluationContext?) -> HCLResult<
      CtyValue?
    >

  /// The custom expression decoder of the type, or `nil` if the type is
  /// not a capsule type or does not implement one.
  public static func decoder(for type: CtyType) -> DecoderFunction? {
    guard type.isCapsuleType else { return nil }
    return type.capsuleExtensionData(customExpressionDecoder) as? DecoderFunction
  }
}
