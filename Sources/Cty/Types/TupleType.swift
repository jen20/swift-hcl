extension CtyType {
  /// The tuple type with the given element types.
  public static func tuple(_ elementTypes: [CtyType]) -> CtyType {
    CtyType(.tuple(TypeNode(types: elementTypes)))
  }

  /// The tuple type with no elements.
  public static let emptyTuple = CtyType.tuple([])

  /// Whether the type is a tuple type, of any element types.
  package var isTupleType: Bool {
    if case .tuple = storage { return true }
    return false
  }

  /// The element types of a tuple type.
  private var tupleTypes: [CtyType] {
    guard case .tuple(let node) = storage else {
      preconditionFailure("\(self) is not a tuple type")
    }
    return node.types
  }

  /// The number of elements of a tuple type.
  ///
  /// - Precondition: The type is a tuple type.
  package var length: Int {
    tupleTypes.count
  }

  /// The type of the element at the given index.
  ///
  /// - Precondition: The type is a tuple type, and the index is less than
  ///   ``length``.
  package func tupleElementType(at index: Int) -> CtyType {
    tupleTypes[index]
  }

  /// The element types of a tuple type.
  ///
  /// - Precondition: The type is a tuple type.
  package var tupleElementTypes: [CtyType] {
    tupleTypes
  }
}
