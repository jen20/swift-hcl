/// An error from a cty operation.
public struct CtyError: Error, Equatable, Sendable, CustomStringConvertible {
  /// The message.
  public let message: String

  /// An error with the given message.
  public init(_ message: String) {
    self.message = message
  }

  /// The message.
  public var description: String { message }
}
