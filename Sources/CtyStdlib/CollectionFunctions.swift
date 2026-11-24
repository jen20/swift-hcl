import Cty

extension CtyFunction {
  /// Returns true if the given collection can be indexed with the given
  /// key without producing an error, or false otherwise.
  public static let hasIndex = CtyFunction(
    description:
      "Returns true if if the given collection can be indexed with the given key without producing an error, or false otherwise.",
    parameters: [
      .init(name: "collection", type: .dynamic, accepting: .dynamicType),
      .init(name: "key", type: .dynamic, accepting: .dynamicType),
    ],
    returning: { args in
      let collectionType = args[0].type
      guard
        collectionType.isTupleType || collectionType.isListType || collectionType.isMapType
          || collectionType == .dynamic
      else {
        throw CtyError("collection must be a list, a map or a tuple")
      }
      return .bool
    },
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].hasElement(at: args[1]) }
  )

  /// Returns the element with the given key from the given collection, or
  /// raises an error if there is no such element.
  public static let index = CtyFunction(
    description:
      "Returns the element with the given key from the given collection, or raises an error if there is no such element.",
    parameters: [
      .init(name: "collection", type: .dynamic),
      .init(name: "key", type: .dynamic, accepting: .dynamicType),
    ],
    returning: { args in
      let collectionType = args[0].type
      let key = args[1]
      let keyType = key.type
      if collectionType.isTupleType {
        if keyType != .number && keyType != .dynamic {
          throw CtyError("key for tuple must be number")
        }
        if !key.isKnown {
          return .dynamic
        }
        let index: Int
        do {
          index = try key.readInt()
        } catch {
          throw CtyError("invalid key for tuple: \(error)")
        }
        let elementTypes = collectionType.tupleElementTypes
        if index >= elementTypes.count || index < 0 {
          throw CtyError("key must be between 0 and \(elementTypes.count) inclusive")
        }
        return elementTypes[index]
      }
      if collectionType.isListType {
        if keyType != .number && keyType != .dynamic {
          throw CtyError("key for list must be number")
        }
        return collectionType.elementType
      }
      if collectionType.isMapType {
        if keyType != .string && keyType != .dynamic {
          throw CtyError("key for map must be string")
        }
        return collectionType.elementType
      }
      throw CtyError("collection must be a list, a map or a tuple")
    },
    implementation: { args, _ in
      // The collection and the key are known here, so the result is known.
      let has = try hasIndex(args[0], args[1])
      if !has.boolValue {
        throw CtyError("invalid index")
      }
      return args[0].element(at: args[1])
    }
  )

  /// Returns the number of elements in the given collection.
  public static let length = CtyFunction(
    description: "Returns the number of elements in the given collection.",
    parameters: [
      .init(
        name: "collection", type: .dynamic, accepting: [.unknown, .dynamicType, .marks])
    ],
    returning: { args in
      let collectionType = args[0].type
      guard
        collectionType.isTupleType || collectionType.isListType || collectionType.isMapType
          || collectionType.isSetType || collectionType == .dynamic
      else {
        throw CtyError("collection must be a list, a map or a tuple")
      }
      return .number
    },
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].length }
  )

  /// Returns the element with the given index from the given list or
  /// tuple, applying the modulo operation to the given index if it's
  /// greater than the number of elements.
  public static let element = CtyFunction(
    description:
      "Returns the element with the given index from the given list or tuple, applying the modulo operation to the given index if it's greater than the number of elements.",
    parameters: [
      .init(name: "list", type: .dynamic, accepting: .marks),
      .init(name: "index", type: .number),
    ],
    returning: { args in
      let listType = args[0].type
      if listType.isListType {
        return listType.elementType
      }
      guard listType.isTupleType else {
        throw CtyError("cannot read elements from \(listType.friendlyName)")
      }
      if !args[1].isKnown {
        // Each element of a tuple can have its own type, so the result
        // type depends on the index.
        return .dynamic
      }
      let elementTypes = listType.tupleElementTypes
      var index: Int
      do {
        index = try args[1].readInt()
      } catch {
        // For example, a fraction where a whole number is required.
        throw CtyError("invalid index: \(error)")
      }
      if elementTypes.isEmpty {
        throw CtyError("cannot use element function with an empty list")
      }
      index %= elementTypes.count
      if index < 0 {
        index += elementTypes.count
      }
      return elementTypes[index]
    },
    implementation: { args, returnType in
      var index: Int
      do {
        index = try args[1].readInt()
      } catch {
        // The type function has checked this already.
        throw CtyError("invalid index: \(error)")
      }
      let (input, marks) = args[0].unmarked()
      let count = input.elementCount
      if count == 0 {
        throw CtyError("cannot use element function with an empty list")
      }
      index %= count
      if index < 0 {
        index += count
      }
      return input.element(at: .number(index)).withMarks(marks)
    }
  )

  /// Returns true if the given value is a value in the given list, tuple,
  /// or set, or false otherwise.
  public static let contains = CtyFunction(
    description:
      "Returns true if the given value is a value in the given list, tuple, or set, or false otherwise.",
    parameters: [
      .init(name: "list", type: .dynamic),
      .init(name: "value", type: .dynamic, accepting: .null),
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let type = args[0].type
      if !type.isListType && !type.isTupleType && !type.isSetType {
        throw CtyError("argument must be list, tuple, or set")
      }
      if args[0].isNull {
        throw CtyError("cannot search a nil list or set")
      }
      if args[0].elementCount == 0 {
        return .false
      }
      if !args[0].isKnown || !args[1].isKnown {
        return .unknown(.bool)
      }
      var containsUnknown = false
      for (_, value) in args[0].elements {
        let equal = args[1].isEqual(to: value)
        if !equal.isKnown {
          // An unknown element can turn out to match, but a later
          // element can match already.
          containsUnknown = true
          continue
        }
        if equal.boolValue {
          return .true
        }
      }
      if containsUnknown {
        return .unknown(.bool)
      }
      return .false
    }
  )
}
