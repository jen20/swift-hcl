/// A set of values of one element type, to build or change the elements of
/// a set value.
///
/// It is to a set value what an array of values is to a list value. Make a
/// set value from it with ``CtyValue/set(_:)-(CtyValueSet)``.
public struct CtyValueSet: Sendable, Sequence {
  var members: CtySet.Set<CtyValue.Storage>

  /// An empty set of the given element type.
  public init(elementType: CtyType) {
    members = CtySet.Set(rules: SetRules(type: elementType))
  }

  /// A set of the given element type with the given values.
  ///
  /// - Precondition: Each value is of the element type.
  public init(elementType: CtyType, values: some Sequence<CtyValue>) {
    self.init(elementType: elementType)
    for value in values {
      insert(value)
    }
  }

  /// The element type of the set.
  public var elementType: CtyType {
    (members.rules as! SetRules).type
  }

  /// Adds the value, if the set does not have an equal value.
  ///
  /// - Precondition: The value is of the element type, and is not marked.
  public mutating func insert(_ value: CtyValue) {
    requireElementType(value)
    members.insert(value.storage)
  }

  /// Removes the value, if it is in the set.
  ///
  /// - Precondition: The value is of the element type, and is not marked.
  public mutating func remove(_ value: CtyValue) {
    requireElementType(value)
    members.remove(value.storage)
  }

  /// Whether the set has the value.
  ///
  /// - Precondition: The value is of the element type, and is not marked.
  public func contains(_ value: CtyValue) -> Bool {
    requireElementType(value)
    return members.contains(value.storage)
  }

  /// The number of values in the set.
  public var count: Int {
    members.count
  }

  /// Whether the set has no values.
  public var isEmpty: Bool {
    members.isEmpty
  }

  /// An iterator over the values, in the order of the elements of a set
  /// value.
  public func makeIterator() -> IndexingIterator<[CtyValue]> {
    let type = elementType
    return members.values.map { CtyValue(type: type, storage: $0) }.makeIterator()
  }

  /// A set with the values of both sets.
  ///
  /// - Precondition: Both sets have the same element type.
  public func union(_ other: CtyValueSet) -> CtyValueSet {
    CtyValueSet(members: members.union(other.members))
  }

  /// A set with the values that both sets have.
  ///
  /// - Precondition: Both sets have the same element type.
  public func intersection(_ other: CtyValueSet) -> CtyValueSet {
    CtyValueSet(members: members.intersection(other.members))
  }

  /// A set with the values of this set that the other set does not have.
  ///
  /// - Precondition: Both sets have the same element type.
  public func subtracting(_ other: CtyValueSet) -> CtyValueSet {
    CtyValueSet(members: members.subtracting(other.members))
  }

  /// A set with the values that only one of the sets has.
  ///
  /// - Precondition: Both sets have the same element type.
  public func symmetricDifference(_ other: CtyValueSet) -> CtyValueSet {
    CtyValueSet(members: members.symmetricDifference(other.members))
  }

  init(members: CtySet.Set<CtyValue.Storage>) {
    self.members = members
  }

  /// Stops the program if the value is not of the element type, or if it
  /// is marked. A set cannot hold marked values.
  private func requireElementType(_ value: CtyValue) {
    precondition(
      !value.isMarked,
      "cannot store marked value directly in a set (make the set itself unknown instead)")
    precondition(
      value.type == elementType,
      "a set of \(elementType) cannot hold a \(value.type) value"
    )
  }
}

extension CtyValueSet: Equatable {
  /// Whether the sets have the same element type and the same values, as
  /// `==` compares values.
  public static func == (lhs: CtyValueSet, rhs: CtyValueSet) -> Bool {
    CtyValue.set(lhs) == .set(rhs)
  }
}
