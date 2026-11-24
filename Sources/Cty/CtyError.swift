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

/// An error at a path in a value.
public struct CtyPathError: Error, Equatable, CustomStringConvertible {
  /// The path of the value that the error is about.
  public let path: CtyPath

  /// The error.
  public let underlying: any Error

  /// An error at the path. If the error is itself a path error, the
  /// result has one path: the path, then the path of that error.
  public init(path: CtyPath, _ error: any Error) {
    if let pathError = error as? CtyPathError {
      self.path = CtyPath(path.steps + pathError.path.steps)
      self.underlying = pathError.underlying
    } else {
      self.path = path
      self.underlying = error
    }
  }

  /// An error at the path with the message.
  public init(path: CtyPath, message: String) {
    self.init(path: path, CtyError(message))
  }

  /// The message of the error, without the path.
  public var message: String { "\(underlying)" }

  /// The path, and the message of the error.
  public var description: String {
    path.steps.isEmpty ? message : "\(path): \(message)"
  }
}

extension CtyPathError {
  /// Whether the errors have the same path and the same message.
  public static func == (lhs: CtyPathError, rhs: CtyPathError) -> Bool {
    lhs.path == rhs.path && lhs.message == rhs.message
  }

  /// The result of the body. An error that it throws is an error at the
  /// path.
  static func at<Result>(_ path: CtyPath, _ body: () throws -> Result)
    throws(CtyPathError) -> Result
  {
    do {
      return try body()
    } catch {
      throw CtyPathError(path: path, error)
    }
  }
}
