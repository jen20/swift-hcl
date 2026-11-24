import Cty
import HCL

extension HCLBody {
  /// Decodes each block of a type in the body as the declaration of a
  /// function:
  ///
  /// ```hcl
  /// function "foo" {
  ///   params = [name]
  ///   result = "Hello, ${name}!"
  /// }
  /// ```
  ///
  /// A call of the function evaluates the `result` expression in a context
  /// that has a variable for each parameter. Put the functions in the
  /// `HCLEvaluationContext` of the expressions that can call them.
  ///
  /// The context is a function, so that a caller can decode the functions
  /// before their context is complete. For example, a language whose functions
  /// can call themselves needs them in their own context. A language can also
  /// give different contexts to declarations in different places, for lexical
  /// scopes.
  ///
  /// - Parameters:
  ///   - blockType: The type of the blocks that declare functions. Choose
  ///     another one if `function` conflicts with the blocks or attributes of
  ///     the application.
  ///   - context: A function that gives the context in which the result
  ///     expressions are evaluated. Its first result that is not `nil` is used
  ///     for every call. If it gives `nil`, a result expression can use only
  ///     its parameters.
  /// - Returns: The functions by name, the content of the body other than the
  ///   declarations, and diagnostics. If the diagnostics have errors, the
  ///   functions can be incomplete.
  public func decodeUserFunctions(
    blockType: String = "function",
    context: @escaping @Sendable () -> HCLEvaluationContext? = { nil }
  ) -> HCLResult<HCLPartial<[String: CtyFunction]>> {
    UserFunctionDecoder.decode(self, blockType: blockType, context: context)
  }
}
