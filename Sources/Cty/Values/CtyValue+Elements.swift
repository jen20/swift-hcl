extension CtyValue {
  /// The elements of a list, map, set, tuple or object, as key and value
  /// pairs.
  ///
  /// The key of an element of a list or a tuple is its index, a number.
  /// The key of an element of a map is its key, a string, and the elements
  /// come in the byte order of the UTF-8 of their keys. The key of an
  /// attribute of an object is its name, and the attributes come in the
  /// order of their names. The key of an element of a set is the element
  /// itself, and the elements come in the order of the set (strings and
  /// numbers sort in order).
  ///
  /// - Precondition: The value is known, not null and not marked, and is
  ///   a collection or a structure (see ``canIterateElements``).
  public var elements: Elements {
    assertUnmarked()
    precondition(isKnown, "an unknown value has no elements")
    precondition(!isNull, "a null value has no elements")
    return Elements(self)
  }

  /// Whether the value is of a type whose elements ``elements`` can give:
  /// a list, map, set, tuple or object type. A marked value cannot give
  /// its elements.
  public var canIterateElements: Bool {
    if isMarked { return false }
    return switch type.storage {
    case .list, .map, .set, .tuple, .object: true
    case .primitive, .dynamic, .capsule: false
    }
  }

  /// The number of elements of a collection or a structure.
  ///
  /// The count of a tuple or an object comes from its type, so the value
  /// can be unknown. A set with unknown elements gives the largest count it
  /// can have, because unknown elements can turn out to equal others.
  ///
  /// - Precondition: The value is not marked, and is a collection or a
  ///   structure. A collection is known and not null.
  package var elementCount: Int {
    assertUnmarked()
    if type.isTupleType {
      // A tuple has a length even if the value is not known.
      return type.length
    }
    if type.isObjectType {
      // The length of an object is the number of its attributes.
      return type.attributeTypes.count
    }
    precondition(isKnown, "value is not known")
    precondition(!isNull, "value is null")
    guard case .compound(let node) = storage, type.isCollectionType else {
      preconditionFailure("value is not a collection")
    }
    switch node.content {
    case .elements(let elements): return elements.count
    case .attributes(let attributes): return attributes.count
    case .set(let set): return set.count
    }
  }

  /// The element values of a collection or a structure, in the order of
  /// ``elements``.
  ///
  /// - Precondition: The value is known, not null and not marked, and is a
  ///   collection or a structure.
  public var arrayValue: [CtyValue] {
    if elementCount == 0 { return [] }
    return elements.map(\.value)
  }

  /// The element values of a map or an object, by key. The elements of a
  /// set of strings are their own keys.
  ///
  /// - Precondition: The value is known, not null and not marked, and is a map, an
  ///   object or a set of strings.
  public var dictionaryValue: [String: CtyValue] {
    if elementCount == 0 { return [:] }
    var result: [String: CtyValue] = [:]
    for (key, value) in elements {
      result[key.stringValue] = value
    }
    return result
  }

  /// The element values of a collection, as a value set of its element
  /// type.
  ///
  /// - Precondition: The value is a known, non-null, unmarked collection.
  public var setValue: CtyValueSet {
    assertUnmarked()
    precondition(type.isCollectionType, "not a collection type")
    return CtyValueSet(elementType: type.elementType, values: elements.lazy.map(\.value))
  }

  /// Whether the set has an element equal to the given value, as a bool
  /// value.
  ///
  /// The result is unknown, but not null, if the set or the element is
  /// unknown, or if the set has unknown elements and no element equals the
  /// value. A value of another type than the element type is never in the
  /// set. The result has the marks of the set and of the value.
  ///
  /// - Precondition: The value is a non-null set.
  public func contains(_ element: CtyValue) -> CtyValue {
    if isMarked || element.isMarked {
      let (set, setMarks) = unmarked()
      let (element, elementMarks) = element.unmarked()
      return set.contains(element).withMarks(setMarks, elementMarks)
    }
    let unknownResult = CtyValue.unknown(.bool).refinedAsNotNull()
    precondition(!isNull, "a null set has no elements")
    if !isKnown { return unknownResult }
    if element.type != .dynamic, let elementType = type.setElementType,
      elementType != .dynamic
    {
      // A set can hold only values of its element type.
      if element.type != elementType { return .false }
    }
    guard case .set(let typeNode) = type.storage else { preconditionFailure("not a set type") }
    if !element.isKnown { return unknownResult }
    // If the set has unknown elements, a known element that is not found
    // can still be one of them.
    let noMatchResult = isWhollyKnown ? CtyValue.false : unknownResult
    if typeNode.types[0] != element.type {
      return .false
    }
    guard case .compound(let node) = storage, case .set(let set) = node.content else {
      preconditionFailure("not a set type")
    }
    return set.contains(element.storage) ? .true : noMatchResult
  }

  /// The number of elements of a collection or a structure, as a number
  /// value.
  ///
  /// The length of a tuple comes from its type, so it is known even if the
  /// value is not. For an unknown collection, the result is an unknown
  /// number in the range of the length. Unknown elements of a set can turn
  /// out to equal other elements, so a set with more than one element and
  /// unknown elements gives an unknown number from 1 to the count. The
  /// result has the marks of the value. Use the string functions for the
  /// length of a string.
  ///
  /// - Precondition: The value is a collection or a tuple, and is not
  ///   null.
  public var length: CtyValue {
    if isMarked {
      let (value, marks) = unmarked()
      return value.length.withMarks(marks)
    }
    if type.isTupleType {
      // A tuple has a length even if the value is not known.
      return .number(type.length)
    }
    if !isKnown {
      // The range of the collection bounds the length.
      let range = self.range
      return CtyValue.unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(
          from: .inclusive(.number(range.minimumLength)),
          to: .inclusive(.number(range.maximumLength ?? Int.max)))
      }
    }
    if type.isSetType {
      // Unknown elements can turn out to equal other elements, so the
      // count of a set with unknown elements is only a bound. One
      // element has nothing to merge with.
      let storeLength = elementCount
      if storeLength == 1 || isWhollyKnown { return .number(storeLength) }
      return CtyValue.unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(1)), to: .inclusive(.number(storeLength)))
      }
    }
    return .number(elementCount)
  }
}
