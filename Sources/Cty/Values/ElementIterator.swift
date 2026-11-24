extension CtyValue {
  /// The elements of a collection or a structure, as key and value pairs.
  ///
  /// See ``CtyValue/elements`` for the keys and the order. The positions are
  /// integers from zero.
  public struct Elements: RandomAccessCollection, Sendable {
    /// The number of elements.
    public let count: Int
    /// The key and the value of the element at an index.
    private let element: @Sendable (Int) -> (key: CtyValue, value: CtyValue)

    init(_ value: CtyValue) {
      guard case .compound(let node) = value.storage else {
        preconditionFailure("a value of type \(value.type.friendlyName) has no elements")
      }
      switch (value.type.storage, node.content) {
      case (.list(let typeNode), .elements(let storages)):
        let type = typeNode.types[0]
        count = storages.count
        element = { (.number($0), CtyValue(type: type, storage: storages[$0])) }
      case (.tuple(let typeNode), .elements(let storages)):
        let types = typeNode.types
        count = storages.count
        element = { (.number($0), CtyValue(type: types[$0], storage: storages[$0])) }
      case (.map(let typeNode), .attributes(let storages)):
        // The keys come in a fixed order, so that the same map always gives
        // the same results.
        let type = typeNode.types[0]
        let sorted = storages.sortedByUTF8()
        count = sorted.count
        element = { (.string(sorted[$0].key), CtyValue(type: type, storage: sorted[$0].value)) }
      case (.object(let typeNode), .attributes(let storages)):
        let names = typeNode.attributeNames
        let types = typeNode.types
        count = names.count
        element = { (.string(names[$0]), CtyValue(type: types[$0], storage: storages[names[$0]]!)) }
      case (.set(let typeNode), .set(let set)):
        let type = typeNode.types[0]
        let storages = set.values
        count = storages.count
        element = {
          let value = CtyValue(type: type, storage: storages[$0])
          return (value, value)
        }
      default:
        preconditionFailure("a value of type \(value.type.friendlyName) has no elements")
      }
    }

    /// The position of the first element, which is zero.
    public var startIndex: Int { 0 }

    /// The position after the last element.
    public var endIndex: Int { count }

    /// The key and the value of the element at the position.
    public subscript(position: Int) -> (key: CtyValue, value: CtyValue) {
      precondition(indices.contains(position), "position out of range")
      return element(position)
    }
  }
}
