import Cty

extension CtyFunction {
  /// Returns a list of the keys of the given map in lexicographical order.
  public static let keys = CtyFunction(
    description: "Returns a list of the keys of the given map in lexicographical order.",
    parameters: [
      .init(
        name: "inputMap",
        description:
          "The map to extract keys from. May instead be an object-typed value, in which case the result is a tuple of the object attributes.",
        type: .dynamic, accepting: [.unknown, .marks])
    ],
    returning: { args in
      let type = args[0].type
      if type.isMapType {
        return .list(.string)
      }
      guard type.isObjectType else {
        throw CtyFunction.ArgumentError(index: 0, message: "must have map or object type")
      }
      return .tuple(Array(repeating: .string, count: type.attributeTypes.count))
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      // Map keys have no marks, so the marks of the elements can go. The
      // result gets the marks of the map itself.
      let (value, marks) = args[0].unmarked()
      if value.type.isObjectType {
        // The object can be unknown, so the names come from its type, in
        // the order of the elements of an object.
        let names = value.type.attributeTypes.keys.sortedByUTF8()
        return CtyValue.tuple(names.map { .string($0) }).withMarks(marks)
      }
      if !value.isKnown {
        return CtyValue.unknown(returnType).withMarks(marks)
      }
      // The elements of a map come in the order of their keys.
      let keys = value.elements.map(\.key)
      return try CtyValue.list(of: .string, keys).withMarks(marks)
    }
  )

  /// Returns the value of the element with the given key from the given
  /// map, or returns the default value if there is no such element.
  public static let lookup = CtyFunction(
    description:
      "Returns the value of the element with the given key from the given map, or returns the default value if there is no such element.",
    parameters: [
      .init(name: "inputMap", type: .dynamic, accepting: .marks),
      .init(name: "key", type: .string, accepting: .marks),
      // Only a result that is the default gets the marks of the default.
      .init(name: "default", type: .dynamic, accepting: .marks),
    ],
    returning: { args in
      let type = args[0].type
      if type.isObjectType {
        if !args[1].isKnown {
          return .dynamic
        }
        let key = args[1].unmarked().value.stringValue
        if type.hasAttribute(key) {
          return type.attributeType(key)
        }
        // Without the attribute, the result is the default.
        return args[2].type
      }
      if type.isMapType {
        do {
          _ = try args[2].converted(to: type.elementType)
        } catch {
          throw CtyFunction.ArgumentError(
            index: 2, message: "the default value must have the same type as the map elements")
        }
        return type.elementType
      }
      throw CtyFunction.ArgumentError(
        index: 0, message: "lookup() requires a map as the first argument")
    },
    implementation: { args, returnType in
      // The result gets the marks of the map and of the key. The default
      // keeps its own marks.
      let (map, mapMarks) = args[0].unmarked()
      let (keyValue, keyMarks) = args[1].unmarked()
      let marks = mapMarks.union(keyMarks)
      let key = keyValue.stringValue
      if !map.isWhollyKnown {
        return CtyValue.unknown(returnType).withMarks(marks)
      }
      if map.type.isObjectType {
        if map.type.hasAttribute(key) {
          return map.attribute(named: key).withMarks(marks)
        }
      } else if map.hasElement(at: .string(key)) == .true {
        return map.element(at: .string(key)).withMarks(marks)
      }
      return try args[2].converted(to: returnType).withMarks(marks)
    }
  )

  /// Merges all of the elements from the given maps into a single map, or
  /// the attributes from given objects into a single object.
  ///
  /// If more than one map or object has the same key, the last one wins.
  public static let merge = CtyFunction(
    description:
      "Merges all of the elements from the given maps into a single map, or the attributes from given objects into a single object.",
    variadicParameter: .init(
      name: "maps", type: .dynamic, accepting: [.null, .dynamicType, .marks]),
    returning: { args in
      // With no arguments, there are no keys or value types, so the result
      // is an empty object.
      if args.isEmpty {
        return .emptyObject
      }
      // The attributes that the result can have.
      var attributes: [String: CtyType] = [:]
      var first: CtyType?
      var matching = true
      var attributesKnown = true
      for value in args {
        var type = value.type
        if type == .dynamic {
          return .dynamic
        }
        if !type.isMapType && !type.isObjectType {
          throw CtyError("arguments must be maps or objects, got \(quoteString(type.friendlyName))")
        }
        // The marks are on the values, so the type does not need them.
        let value = value.unmarked().value
        if type.isObjectType {
          // A null object has no attributes.
          if value.isNull {
            type = .emptyObject
          }
          attributes.merge(type.attributeTypes) { $1 }
        } else if value.isNull {
          // A null map adds nothing.
        } else if value.isKnown {
          let elementType = value.type.elementType
          for (key, _) in value.elements {
            attributes[key.stringValue] = elementType
          }
        } else {
          // With an unknown map, the attributes are not known.
          attributesKnown = false
        }

        guard let first else {
          first = type
          continue
        }
        if matching && type != first {
          matching = false
        }
      }
      if matching, let first {
        return first
      }
      // With unknown maps and objects, the attributes are not known.
      if !attributesKnown {
        return .dynamic
      }
      return .object(attributes)
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      // The result gets the marks of the maps and the objects. The marks
      // of their elements stay on the elements.
      var output: [String: CtyValue] = [:]
      var marks = CtyValueMarks()
      for arg in args where !arg.isNull {
        let (arg, argMarks) = arg.unmarked()
        marks = marks.union(argMarks)
        for (key, element) in arg.elements {
          output[key.stringValue] = element
        }
      }
      if returnType.isMapType {
        return try CtyValue.map(of: returnType.elementType, output).withMarks(marks)
      }
      if returnType.isObjectType || returnType == .dynamic {
        return CtyValue.object(output).withMarks(marks)
      }
      preconditionFailure("the return type of merge is \(returnType.friendlyName)")
    }
  )

  /// Returns the values of elements of a given map, or the values of
  /// attributes of a given object, in lexicographic order by key or
  /// attribute name.
  public static let values = CtyFunction(
    description:
      "Returns the values of elements of a given map, or the values of attributes of a given object, in lexicographic order by key or attribute name.",
    parameters: [.init(name: "mapping", type: .dynamic, accepting: .marks)],
    returning: { args in
      let type = args[0].type
      if type.isMapType {
        return .list(type.elementType)
      }
      if type.isObjectType {
        // A tuple of the attribute types, in the order of the attribute
        // names, which is the order of the elements of an object.
        let attributeTypes = type.attributeTypes
        let names = attributeTypes.keys.sortedByUTF8()
        return .tuple(names.map { attributeTypes[$0]! })
      }
      throw CtyError("values() requires a map as the first argument")
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      // The elements of a map or an object come in the order of their
      // keys, and keep their marks. The result gets the marks of the map.
      let (mapping, marks) = args[0].unmarked()
      let values = mapping.elements.map(\.value)
      if returnType.isTupleType {
        return CtyValue.tuple(values).withMarks(marks)
      }
      return try CtyValue.list(of: returnType.elementType, values).withMarks(marks)
    }
  )

  /// Constructs a map from a list of keys and a corresponding list of
  /// values, which must both be of the same length.
  public static let zipMap = CtyFunction(
    description:
      "Constructs a map from a list of keys and a corresponding list of values, which must both be of the same length.",
    parameters: [
      .init(name: "keys", type: .list(.string), accepting: .marks),
      .init(name: "values", type: .dynamic, accepting: .marks),
    ],
    returning: { args in
      let keys = args[0]
      let valuesType = args[1].type
      if valuesType.isListType {
        return .map(valuesType.elementType)
      }
      guard valuesType.isTupleType else {
        throw CtyError("values argument must be a list or tuple value")
      }
      if !keys.isWhollyKnown {
        // With a tuple, the result is an object, and its type needs all
        // the keys.
        return .dynamic
      }
      // The type shows the keys, even if the keys are marked. The result
      // value has their marks.
      let keyValues = keys.unmarked().value.arrayValue
      let valueTypes = valuesType.tupleElementTypes
      if keyValues.count != valueTypes.count {
        throw CtyError(
          "number of keys (\(keyValues.count)) does not match number of values (\(valueTypes.count))"
        )
      }
      var attributeTypes: [String: CtyType] = [:]
      for (i, keyValue) in keyValues.enumerated() {
        let key = keyValue.unmarked().value
        if key.isNull {
          throw CtyError("keys list has null value at index \(i)")
        }
        attributeTypes[key.stringValue] = valueTypes[i]
      }
      return .object(attributeTypes)
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      // The result gets the marks of the keys list and of the values.
      let (keys, keysMarks) = args[0].unmarked()
      let (values, valuesMarks) = args[1].unmarked()
      var marks = keysMarks.union(valuesMarks)
      if !keys.isWhollyKnown {
        // Map keys and object attributes cannot be unknown, so the whole
        // result is unknown.
        return CtyValue.unknown(returnType).withMarks(marks)
      }
      // The keys and the values are known and not null here.
      if keys.elementCount != values.elementCount {
        throw CtyError(
          "number of keys (\(keys.elementCount)) does not match number of values (\(values.elementCount))"
        )
      }
      var output: [String: CtyValue] = [:]
      // Keys cannot have marks, so the result also gets the marks of each
      // key.
      for (i, (_, key)) in keys.elements.enumerated() {
        let (keyValue, keyMarks) = key.unmarked()
        if keyValue.isNull {
          throw CtyFunction.ArgumentError(index: 0, message: "key at index \(i) is null")
        }
        output[keyValue.stringValue] = values.element(at: .number(i))
        marks = marks.union(keyMarks)
      }
      if returnType.isMapType {
        return try CtyValue.map(of: returnType.elementType, output).withMarks(marks)
      }
      if returnType.isObjectType {
        return CtyValue.object(output).withMarks(marks)
      }
      // The type function cannot give another type.
      throw CtyError(
        "internally selected incorrect result type \(returnType.friendlyName) (this is a bug)")
    }
  )
}
