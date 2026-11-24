// This walks the value with a stack on the heap, not by recursion.

extension CtyValue {
  /// The value with each unknown value in it, at any depth, replaced with
  /// a null value of the same type. The marks stay as they are.
  ///
  /// Use it to encode a value in a format that cannot hold unknown values,
  /// such as JSON, when the caller does not need to keep them.
  public func replacingUnknownsWithNulls() -> CtyValue {
    // A null value has the type of the unknown value it replaces, so each
    // rebuilt collection keeps its element type and the transform cannot
    // throw.
    try! transformed(
      entering: { _, value in
        if value.isKnown { return value }
        return CtyValue.null(value.type).withMarks(value.marks)
      },
      exiting: { _, value in value })
  }
}
