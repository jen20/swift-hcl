extension CtyFunction {
  /// An error about one argument of a call.
  ///
  /// The underlying error can be a ``CtyPathError``. Then the error is
  /// about a value inside the argument.
  public struct ArgumentError: Error, Equatable, CustomStringConvertible {
    /// The position of the argument in the arguments of the call, from zero.
    ///
    /// The position counts all the arguments. For a function with one
    /// positional parameter, the first variadic argument has the index 1.
    public let index: Int

    /// The error.
    public let underlying: any Error

    /// An error about the argument at the index, which counts all the
    /// arguments of the call from zero.
    public init(index: Int, _ error: any Error) {
      self.index = index
      self.underlying = error
    }

    /// An error about the argument at the index, which counts all the
    /// arguments of the call from zero, with the message.
    public init(index: Int, message: String) {
      self.init(index: index, CtyError(message))
    }

    /// The message of the underlying error, without the argument.
    public var message: String { "\(underlying)" }

    /// The position of the argument, where the first one is 1, and the
    /// message of the underlying error.
    public var description: String {
      // A caller can give any index, and `Int.max + 1` overflows.
      let position = index < 0 ? "\(index + 1)" : "\(index.magnitude + 1)"
      return "argument \(position): \(message)"
    }

    /// Whether the errors have the same index and the same message.
    public static func == (lhs: ArgumentError, rhs: ArgumentError) -> Bool {
      lhs.index == rhs.index && lhs.message == rhs.message
    }
  }

  /// An error for a function that broke its own rules: its implementation
  /// returned a value that does not conform to the return type.
  public struct InvalidResultError: Error, CustomStringConvertible {
    /// The value that the implementation returned.
    public let result: CtyValue

    /// The type that the result must conform to.
    public let returnType: CtyType

    init(result: CtyValue, returnType: CtyType) {
      self.result = result
      self.returnType = returnType
    }

    /// The message.
    public var description: String {
      "the function returned a value of type \(result.type.friendlyName), but its return type is "
        + returnType.friendlyName
    }
  }
}
