// This walks attribute types in the order of the attribute names.

extension CtyConvert {
  /// A unified type and the conversion of each given type to it.
  typealias Unified = (type: CtyType, conversions: [CtyConversion?])

  /// Unification walks the nested types several times, and tries each
  /// preference in turn when it fails, so it is slow for many types or
  /// for large types.
  static func unifyDeferred(_ types: [CtyType], unsafe: Bool) -> Trampoline<Unified?> {
    .later {
      if types.isEmpty { return .value(nil) }

      // If all of the types are of the same structural kind, a new type
      // that is not one of them can be their unified type. Try that before
      // the general rule, because in unsafe mode an object type converts
      // to a subset of itself, which is a less useful result.
      var mapCount = 0
      var listCount = 0
      var setCount = 0
      var objectCount = 0
      var tupleCount = 0
      var dynamicCount = 0
      for type in types {
        switch type.kind {
        case .map: mapCount += 1
        case .list: listCount += 1
        case .set: setCount += 1
        case .object: objectCount += 1
        case .tuple: tupleCount += 1
        case .dynamic: dynamicCount += 1
        case .bool, .number, .string, .capsule: break
        }
      }
      let hasDynamic = dynamicCount > 0
      let general = { unifyGeneral(types, unsafe: unsafe) }
      if mapCount > 0 && mapCount + dynamicCount == types.count {
        return unifyCollectionTypes(CtyType.map, types, unsafe: unsafe, hasDynamic: hasDynamic)
      }
      if mapCount > 0 && mapCount + objectCount + dynamicCount == types.count {
        // Objects often hold map data. Try to unify them as maps before
        // the general rule.
        return unifyObjectsAsMaps(types, unsafe: unsafe).then { unified in
          if let unified, unified.type.isMapType { return .value(unified) }
          return general()
        }
      }
      if listCount > 0 && listCount + dynamicCount == types.count {
        return unifyCollectionTypes(CtyType.list, types, unsafe: unsafe, hasDynamic: hasDynamic)
      }
      if listCount > 0 && listCount + tupleCount + dynamicCount == types.count {
        // Tuples are often lists in disguise.
        return unifyTuplesAsList(types, unsafe: unsafe).then { unified in
          if let unified, unified.type.isListType { return .value(unified) }
          return general()
        }
      }
      if setCount > 0 && setCount + dynamicCount == types.count {
        return unifyCollectionTypes(CtyType.set, types, unsafe: unsafe, hasDynamic: hasDynamic)
      }
      if objectCount > 0 && objectCount + dynamicCount == types.count {
        return unifyObjectTypes(types, unsafe: unsafe, hasDynamic: hasDynamic)
      }
      if tupleCount > 0 && tupleCount + dynamicCount == types.count {
        return unifyTupleTypes(types, unsafe: unsafe, hasDynamic: hasDynamic)
      }
      if objectCount > 0 && tupleCount > 0 {
        // Object and tuple types never unify.
        return .value(nil)
      }
      return general()
    }
  }

  /// The first type in the preference order of ``sortTypes(_:)`` to which
  /// all of the types convert.
  private static func unifyGeneral(_ types: [CtyType], unsafe: Bool) -> Trampoline<Unified?> {
    sortTypes(types).then { order in
      var result: Unified?
      var tried: Set<CtyType> = []
      return Trampoline.allSatisfy(order) { index in
        let wanted = types[index]
        guard tried.insert(wanted).inserted else { return .value(true) }
        return conversions(types, to: wanted, unsafe: unsafe, skipping: index).map {
          conversions in
          guard let conversions else { return true }
          result = (wanted, conversions)
          return false
        }
      }.map { _ in result }
    }
  }

  /// The conversion of each type to the target type, with `nil` for the
  /// type at `skipping` and for each type that is the target type, or
  /// `nil` if a type has no conversion.
  private static func conversions(
    _ types: [CtyType], to target: CtyType, unsafe: Bool, skipping: Int? = nil
  ) -> Trampoline<[CtyConversion?]?> {
    var conversions: [CtyConversion?] = []
    return Trampoline.allSatisfy(types.enumerated()) { index, type in
      if index == skipping || type == target {
        conversions.append(nil)
        return .value(true)
      }
      return getConversion(type, target, unsafe: unsafe).map { node in
        guard let node else { return false }
        conversions.append(CtyConversion(.node(node)))
        return true
      }
    }.map { found in found ? conversions : nil }
  }

  private static func unifyTuplesAsList(_ types: [CtyType], unsafe: Bool) -> Trampoline<Unified?> {
    let tupleIndices = types.indices.filter { types[$0].isTupleType }
    return unifyTupleTypesToList(tupleIndices.map { types[$0] }, unsafe: unsafe).then {
      tuplesUnified in
      guard let tuplesUnified, tuplesUnified.type.isListType else { return .value(nil) }
      // The tuples unify as a list. Unify again with that list type in
      // place of the tuples.
      var listed = types
      for index in tupleIndices { listed[index] = tuplesUnified.type }
      return unifyDeferred(listed, unsafe: unsafe).map { unified in
        guard var unified, unified.type.isListType else { return nil }
        wrap(&unified, tupleIndices, tuplesUnified.conversions)
        return unified
      }
    }
  }

  private static func unifyObjectsAsMaps(_ types: [CtyType], unsafe: Bool) -> Trampoline<Unified?> {
    let objectIndices = types.indices.filter { types[$0].isObjectType }
    return unifyObjectTypesToMap(objectIndices.map { types[$0] }, unsafe: unsafe).then {
      objectsUnified in
      guard let objectsUnified, objectsUnified.type.isMapType else { return .value(nil) }
      // The objects unify as a map. Unify again with that map type in
      // place of the objects.
      var mapped = types
      for index in objectIndices { mapped[index] = objectsUnified.type }
      return unifyDeferred(mapped, unsafe: unsafe).map { unified in
        guard var unified, unified.type.isMapType else { return nil }
        wrap(&unified, objectIndices, objectsUnified.conversions)
        return unified
      }
    }
  }

  /// Puts the inner conversions in front of the conversions at the
  /// indices.
  private static func wrap(_ unified: inout Unified, _ indices: [Int], _ inner: [CtyConversion?]) {
    for (innerIndex, index) in indices.enumerated() {
      guard let outer = unified.conversions[index] else {
        unified.conversions[index] = inner[innerIndex]
        continue
      }
      guard let first = inner[innerIndex] else {
        preconditionFailure("no conversion of a structural type to its collection type")
      }
      unified.conversions[index] = CtyConversion(.chain(first, outer))
    }
  }

  private static func unifyCollectionTypes(
    _ collectionType: @escaping (CtyType) -> CtyType, _ types: [CtyType], unsafe: Bool,
    hasDynamic: Bool
  ) -> Trampoline<Unified?> {
    // With dynamic types in the input, the path through here is not known
    // until they are known, so the result is dynamic.
    if hasDynamic { return .value(unifyAllAsDynamic(types)) }

    return unifyDeferred(types.map(\.elementType), unsafe: unsafe).then { elementUnified in
      guard let elementUnified else { return .value(nil) }
      let result = collectionType(elementUnified.type)
      return conversions(types, to: result, unsafe: unsafe).map { conversions in
        conversions.map { (result, $0) }
      }
    }
  }

  private static func unifyObjectTypes(_ types: [CtyType], unsafe: Bool, hasDynamic: Bool)
    -> Trampoline<Unified?>
  {
    if hasDynamic { return .value(unifyAllAsDynamic(types)) }

    // The object types unify as an object type if they have the same
    // attribute names and the types of each attribute unify. If not, they
    // can unify as a map type. Unification is stricter than conversion:
    // an object type with an attribute does not unify with the empty
    // object type, because that result would be surprising and useless.
    let firstNames = sortedAttributes(types[0]).map(\.name)
    for type in types.dropFirst() where sortedAttributes(type).map(\.name) != firstNames {
      return unifyObjectTypesToMap(types, unsafe: unsafe)
    }

    var attributeTypes: [String: CtyType] = [:]
    return Trampoline.allSatisfy(firstNames) { name in
      return unifyDeferred(types.map { $0.attributeType(name) }, unsafe: unsafe).map {
        // If one attribute does not unify, the attributes cannot unify as
        // a map either.
        guard let unified = $0 else { return false }
        attributeTypes[name] = unified.type
        return true
      }
    }.then { found in
      guard found else { return .value(nil) }
      let result = CtyType.object(attributeTypes)
      return conversions(types, to: result, unsafe: unsafe).then { conversions in
        guard let conversions else { return unifyObjectTypesToMap(types, unsafe: unsafe) }
        return .value((result, conversions))
      }
    }
  }

  private static func unifyObjectTypesToMap(_ types: [CtyType], unsafe: Bool)
    -> Trampoline<Unified?>
  {
    let attributeTypes = types.flatMap { sortedAttributes($0).map(\.type) }
    return unifyDeferred(attributeTypes, unsafe: unsafe).then { elementUnified in
      guard let elementUnified else { return .value(nil) }
      let result = CtyType.map(elementUnified.type)
      return conversions(types, to: result, unsafe: unsafe).map { conversions in
        conversions.map { (result, $0) }
      }
    }
  }

  private static func unifyTupleTypes(_ types: [CtyType], unsafe: Bool, hasDynamic: Bool)
    -> Trampoline<Unified?>
  {
    if hasDynamic { return .value(unifyAllAsDynamic(types)) }

    // The tuple types unify as a tuple type if they have the same length
    // and the types of each element unify. If not, they can unify as a
    // list type.
    let length = types[0].length
    for type in types.dropFirst() where type.length != length {
      return unifyTupleTypesToList(types, unsafe: unsafe)
    }

    var elementTypes: [CtyType] = []
    return Trampoline.allSatisfy(0..<length) { index in
      unifyDeferred(types.map { $0.tupleElementType(at: index) }, unsafe: unsafe).map {
        guard let unified = $0 else { return false }
        elementTypes.append(unified.type)
        return true
      }
    }.then { found in
      guard found else { return .value(nil) }
      let result = CtyType.tuple(elementTypes)
      return conversions(types, to: result, unsafe: unsafe).then { conversions in
        guard let conversions else { return unifyTupleTypesToList(types, unsafe: unsafe) }
        return .value((result, conversions))
      }
    }
  }

  private static func unifyTupleTypesToList(_ types: [CtyType], unsafe: Bool)
    -> Trampoline<Unified?>
  {
    let elementTypes = types.flatMap(\.tupleElementTypes)
    return unifyDeferred(elementTypes, unsafe: unsafe).then { elementUnified in
      guard let elementUnified else { return .value(nil) }
      let result = CtyType.list(elementUnified.type)
      return conversions(types, to: result, unsafe: unsafe).map { conversions in
        conversions.map { (result, $0) }
      }
    }
  }

  private static func unifyAllAsDynamic(_ types: [CtyType]) -> Unified {
    (.dynamic, types.map { _ in CtyConversion(.dynamic) })
  }
}
