extension CtyConvert {
  /// Converts each element of a collection with the conversion, if there
  /// is one, and gives the results. A null result loses the optional
  /// attributes of its type when `normalizeNulls` is set.
  private static func convertElements(
    _ elements: [CtyValue], _ conversions: @escaping (Int) -> ConversionNode?, _ path: PathLink?,
    normalizeNulls: Bool
  ) -> Deferred<[CtyValue]> {
    var results: [CtyValue] = []
    results.reserveCapacity(elements.count)
    return Deferred.forEach(elements.enumerated()) { index, element in
      let converted: Deferred<CtyValue>
      if let conversion = conversions(index) {
        converted = apply(conversion, to: element, at: PathLink(path, .index(.number(index))))
      } else {
        converted = .value(element)
      }
      return converted.map { result in
        if normalizeNulls && result.isNull {
          results.append(.null(result.type.withoutOptionalAttributes()))
        } else {
          results.append(result)
        }
      }
    }.map { results }
  }

  /// The element type of a collection of the results of converting the
  /// elements of the value to the element type. With no results, a
  /// concrete element type is preferred.
  private static func resultElementType(
    _ results: [CtyValue], _ elementType: CtyType, _ value: CtyValue
  ) -> CtyType {
    CtyValue.elementType(
      of: results,
      otherwise: elementType == .dynamic
        ? value.type.elementType : elementType.withoutOptionalAttributes())
  }

  /// The collection that the body builds. If it throws, the error is
  /// an error at the path with the message.
  private static func collection(
    at path: PathLink?, _ message: String, _ body: () throws -> CtyValue
  ) throws -> CtyValue {
    do {
      return try body()
    } catch {
      throw pathError(at: path, message)
    }
  }

  /// Converts each element of a list or a set, if there is a conversion,
  /// and gives a list.
  static func collectionToList(
    _ elementType: CtyType, _ conversion: ConversionNode?, _ value: CtyValue, at path: PathLink?
  ) -> Deferred<CtyValue> {
    if !value.length.isKnown {
      // A set with unknown elements has an unknown length, so the number
      // of elements of the list is unknown too.
      return .value(.unknown(.list(value.type.elementType)))
    }
    let elements = value.elements.map(\.value)
    return convertElements(elements, { _ in conversion }, path, normalizeNulls: true).map {
      results in
      let elementType = resultElementType(results, elementType, value)
      return try collection(at: path, "element types must all match for conversion to list") {
        try .list(of: elementType, results)
      }
    }
  }

  /// Converts each element of a list or a set, if there is a conversion,
  /// and gives a set.
  static func collectionToSet(
    _ elementType: CtyType, _ conversion: ConversionNode?, _ value: CtyValue, at path: PathLink?
  ) -> Deferred<CtyValue> {
    let elements = value.elements.map(\.value)
    return convertElements(elements, { _ in conversion }, path, normalizeNulls: true).map {
      results in
      let elementType = resultElementType(results, elementType, value)
      return try collection(at: path, "element types must all match for conversion to set") {
        try .set(of: elementType, results)
      }
    }
  }

  /// Converts each element of a map, if there is a conversion, and gives
  /// a map.
  static func collectionToMap(
    _ elementType: CtyType, _ conversion: ConversionNode?, _ value: CtyValue, at path: PathLink?
  ) -> Deferred<CtyValue> {
    let elements = Array(value.elements)
    var results: [String: CtyValue] = [:]
    return Deferred.forEach(elements) { key, element in
      // The keys of a map are strings, so they need no conversion.
      let name = key.stringValue
      guard let conversion else {
        results[name] = element
        return .value(())
      }
      return apply(conversion, to: element, at: PathLink(path, .index(key))).map {
        results[name] = $0
      }
    }.then {
      let unified: Deferred<[String: CtyValue]>
      if elementType.isCollectionType || elementType.isObjectType {
        unified = conversionUnifyCollectionElements(results, path, unsafe: false)
      } else {
        unified = .value(results)
      }
      return unified.map { results in
        let ordered = CtyValue.valuesInKeyOrder(results)
        let elementType = resultElementType(ordered, elementType, value)
        return try collection(at: path, "element types must all match for conversion to map") {
          try .map(of: elementType, results)
        }
      }
    }
  }

  /// The element type for the conversion of a tuple type or an object type
  /// to a collection: the given type, or if it is the dynamic type,
  /// the unified type of the element types, or `nil` if there is none.
  private static func collectionElementType(
    _ given: CtyType, _ types: [CtyType], unsafe: Bool, requireAllDynamic: Bool
  ) -> Trampoline<CtyType?> {
    guard given == .dynamic else { return .value(given) }
    // The caller wants a type to which all of the elements convert.
    return unifyDeferred(types, unsafe: unsafe).map { unified in
      guard let type = unified?.type else { return nil }
      // If the unified type is still dynamic, the collection is valid
      // only if all of its elements are of the dynamic type.
      if requireAllDynamic && type == .dynamic
        && types.contains(where: { $0 != .dynamic })
      {
        return nil
      }
      return type
    }
  }

  /// The conversions of the types to the element type: `nil` for a type
  /// that is the element type. It gives `nil` if a type has no conversion.
  private static func elementConversions(
    _ types: [CtyType], _ elementType: CtyType, unsafe: Bool
  ) -> Trampoline<[ConversionNode?]?> {
    var conversions: [ConversionNode?] = []
    return Trampoline.allSatisfy(types) { type in
      if type == elementType {
        conversions.append(nil)
        return .value(true)
      }
      return getConversion(type, elementType, unsafe: unsafe).map {
        conversions.append($0)
        return $0 != nil
      }
    }.map { found in found ? conversions : nil }
  }

  /// The conversion of a tuple type to a set with the element type.
  static func conversionTupleToSet(_ tupleType: CtyType, _ setElementType: CtyType, unsafe: Bool)
    -> Trampoline<Plan?>
  {
    let tupleTypes = tupleType.tupleElementTypes
    if tupleTypes.isEmpty {
      return .value((.constant(.emptySet(of: setElementType.withoutOptionalAttributes())), []))
    }
    return collectionElementType(
      setElementType, tupleTypes, unsafe: unsafe, requireAllDynamic: true
    ).then { elementType in
      guard let elementType else { return .value(nil) }
      return elementConversions(tupleTypes, elementType, unsafe: unsafe).map {
        $0.map { (.tupleToSet, $0) }
      }
    }
  }

  static func tupleToSet(_ node: ConversionNode, _ value: CtyValue, at path: PathLink?)
    -> Deferred<CtyValue>
  {
    let elements = value.elements.map(\.value)
    return convertElements(elements, { node.children[$0] }, path, normalizeNulls: true).map {
      results in
      let elementType = CtyValue.elementType(of: results, otherwise: .dynamic)
      return try collection(at: path, "element types must all match for conversion to set") {
        try .set(of: elementType, results)
      }
    }
  }

  /// The conversion of a tuple type to a list with the element type.
  static func conversionTupleToList(
    _ tupleType: CtyType, _ listElementType: CtyType, unsafe: Bool
  ) -> Trampoline<Plan?> {
    let tupleTypes = tupleType.tupleElementTypes
    if tupleTypes.isEmpty {
      return .value((.constant(.emptyList(of: listElementType.withoutOptionalAttributes())), []))
    }
    return collectionElementType(
      listElementType, tupleTypes, unsafe: unsafe, requireAllDynamic: true
    ).then { elementType in
      guard let elementType else { return .value(nil) }
      return elementConversions(tupleTypes, elementType, unsafe: unsafe).map {
        $0.map { (.tupleToList(unsafe: unsafe), $0) }
      }
    }
  }

  static func tupleToList(
    _ node: ConversionNode, _ unsafe: Bool, _ value: CtyValue, at path: PathLink?
  ) -> Deferred<CtyValue> {
    let elements = value.elements.map(\.value)
    return convertElements(elements, { node.children[$0] }, path, normalizeNulls: false).then {
      results in
      // The path of an error from the unification ends with the step of
      // the last element.
      let lastPath = PathLink(path, .index(.number(results.count - 1)))
      return conversionUnifyListElements(results, lastPath, unsafe: unsafe).map { results in
        let elementType = CtyValue.elementType(of: results, otherwise: .dynamic)
        return try collection(at: path, "element types must all match for conversion to list") {
          try .list(of: elementType, results)
        }
      }
    }
  }

  /// The conversion of an object type to a map with the element type.
  static func conversionObjectToMap(
    _ objectType: CtyType, _ mapElementType: CtyType, unsafe: Bool
  ) -> Trampoline<Plan?> {
    let attributes = sortedAttributes(objectType)
    if attributes.isEmpty {
      return .value((.constant(.emptyMap(of: mapElementType.withoutOptionalAttributes())), []))
    }
    let types = attributes.map(\.type)
    return collectionElementType(
      mapElementType, types, unsafe: unsafe, requireAllDynamic: false
    ).then { elementType in
      guard let elementType else { return .value(nil) }
      return elementConversions(types, elementType, unsafe: unsafe).map {
        $0.map {
          (
            .objectToMap(
              elementType: elementType, names: attributes.map(\.name), unsafe: unsafe), $0
          )
        }
      }
    }
  }

  static func objectToMap(
    _ node: ConversionNode, _ elementType: CtyType, _ names: [String], _ unsafe: Bool,
    _ value: CtyValue, at path: PathLink?
  ) -> Deferred<CtyValue> {
    let conversionIndex = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
    let attributes = Array(value.elements)
    var results: [String: CtyValue] = [:]
    return Deferred.forEach(attributes) { key, element in
      let name = key.stringValue
      guard let conversionAt = conversionIndex[name], let conversion = node.children[conversionAt]
      else {
        results[name] = element
        return .value(())
      }
      return apply(conversion, to: element, at: PathLink(path, .index(key))).map {
        results[name] = $0
      }
    }.then {
      let unified: Deferred<[String: CtyValue]>
      if elementType.isCollectionType || elementType.isObjectType {
        unified = conversionUnifyCollectionElements(results, path, unsafe: unsafe)
      } else {
        unified = .value(results)
      }
      return unified.map { results in
        let ordered = CtyValue.valuesInKeyOrder(results)
        let elementType = CtyValue.elementType(of: ordered, otherwise: elementType)
        return try collection(at: path, "attribute types must all match for conversion to map") {
          try .map(of: elementType, results)
        }
      }
    }
  }

  /// The conversion of a map type to an object type. The attribute types
  /// must all be compatible with the element type of the map.
  static func conversionMapToObject(_ mapType: CtyType, _ objectType: CtyType, unsafe: Bool)
    -> Trampoline<Plan?>
  {
    let attributes = sortedAttributes(objectType)
    let mapElementType = mapType.elementType
    var names: [String] = []
    var conversions: [ConversionNode?] = []
    return Trampoline.allSatisfy(attributes) { name, attributeType in
      // An attribute of the element type needs no conversion, and has no
      // name in the list.
      if attributeType == mapElementType { return .value(true) }
      return getConversion(mapElementType, attributeType, unsafe: unsafe).map { conversion in
        if conversion == nil {
          // In unsafe mode, an optional attribute without a conversion
          // can still work if the map has no element for it. The
          // conversion then fails only if it has one.
          guard objectType.isAttributeOptional(name) && (unsafe) else { return false }
        }
        names.append(name)
        conversions.append(conversion)
        return true
      }
    }.map { found in
      found ? (.mapToObject(objectType: objectType, names: names), conversions) : nil
    }
  }

  static func mapToObject(
    _ node: ConversionNode, _ objectType: CtyType, _ names: [String], _ value: CtyValue,
    at path: PathLink?
  ) -> Deferred<CtyValue> {
    let attributeTypes = objectType.attributeTypes
    let conversionIndex = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
    let elements = Array(value.elements)
    var results: [String: CtyValue] = [:]
    return Deferred.forEach(elements) { key, element in
      let name = key.stringValue
      // A key with no attribute is not in the result.
      guard attributeTypes[name] != nil else { return .value(()) }

      let converted: Deferred<CtyValue>
      if let conversionAt = conversionIndex[name] {
        guard let conversion = node.children[conversionAt] else {
          // An optional attribute whose type the element type cannot
          // convert to, and the map has an element for it.
          return Deferred(mismatchMessageDeferred(element.type, objectType.attributeType(name))).map
          {
            message -> Void in
            throw pathError(
              at: path,
              "map element type is incompatible with attribute \(quoteString(name)): \(message)")
          }
        }
        converted = apply(conversion, to: element, at: PathLink(path, .index(key)))
      } else {
        converted = .value(element)
      }
      return converted.map { result in
        results[name] = result.isNull ? .null(result.type.withoutOptionalAttributes()) : result
      }
    }.map {
      for (name, type) in sortedAttributes(objectType) where results[name] == nil {
        guard objectType.isAttributeOptional(name) else {
          throw pathError(
            at: path, "map has no element for required attribute \(quoteString(name))")
        }
        results[name] = .null(type)
      }
      return .object(results)
    }
  }

  /// The elements converted to their unified type.
  static func conversionUnifyCollectionElements(
    _ elements: [String: CtyValue], _ path: PathLink?, unsafe: Bool
  ) -> Deferred<[String: CtyValue]> {
    // No elements have no unified type, and need none.
    if elements.isEmpty { return .value(elements) }
    // The order of the keys makes the result the same each time.
    return Deferred(unifyDeferred(elements.sortedByUTF8().map(\.value.type), unsafe: unsafe)).then {
      unified in
      guard let unifiedType = unified?.type else {
        throw pathError(at: path, "cannot find a common base type for all elements")
      }
      var results: [String: CtyValue] = [:]
      return Deferred.forEach(elements.sortedByUTF8()) { key, element in
        if element.type == unifiedType {
          results[key] = element
          return .value(())
        }
        return Deferred(getConversion(element.type, unifiedType, unsafe: unsafe)).then {
          conversion in
          guard let conversion else {
            preconditionFailure("no conversion to the unified type")
          }
          return apply(conversion, to: element, at: PathLink(path, .index(.string(key)))).map {
            results[key] = $0
          }
        }
      }.map { results }
    }
  }

  /// The elements converted to their unified type.
  static func conversionUnifyListElements(
    _ elements: [CtyValue], _ path: PathLink?, unsafe: Bool
  ) -> Deferred<[CtyValue]> {
    Deferred(unifyDeferred(elements.map(\.type), unsafe: unsafe)).then { unified in
      guard let unifiedType = unified?.type else {
        throw pathError(at: path, "cannot find a common base type for all elements")
      }
      var results: [CtyValue] = []
      return Deferred.forEach(elements.enumerated()) { index, element in
        if element.type == unifiedType {
          results.append(element)
          return .value(())
        }
        return Deferred(getConversion(element.type, unifiedType, unsafe: unsafe)).then {
          conversion in
          guard let conversion else {
            preconditionFailure("no conversion to the unified type")
          }
          return apply(conversion, to: element, at: PathLink(path, .index(.number(index)))).map {
            results.append($0)
          }
        }
      }.map { results }
    }
  }
}
