import Cty

extension CtyFunction {
  /// Returns true if the given set contains the given element, or false
  /// otherwise.
  public static let setHasElement = CtyFunction(
    description: "Returns true if the given set contains the given element, or false otherwise.",
    parameters: [
      .init(name: "set", type: .set(.dynamic), accepting: .dynamicType),
      .init(name: "elem", type: .dynamic, accepting: .dynamicType),
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].contains(args[1]) }
  )

  /// Returns the union of all given sets.
  ///
  /// The element types of the sets must unify to one type. The union is
  /// made after the conversion to that type, which can merge elements that
  /// were distinct. At least one set must be given.
  public static let setUnion = CtyFunction(
    description: "Returns the union of all given sets.",
    parameters: [firstSet],
    variadicParameter: otherSets,
    returning: setOperationReturnType,
    refineResult: refineNonNull,
    implementation: setOperation(allowUnknowns: true) { $0.union($1) }
  )

  /// Returns the intersection of all given sets.
  ///
  /// The element types of the sets must unify to one type. The
  /// intersection is made after the conversion to that type, which can
  /// merge elements that were distinct. At least one set must be given.
  public static let setIntersection = CtyFunction(
    description: "Returns the intersection of all given sets.",
    parameters: [firstSet],
    variadicParameter: otherSets,
    returning: setOperationReturnType,
    refineResult: refineNonNull,
    implementation: setOperation(allowUnknowns: false) { $0.intersection($1) }
  )

  /// Returns the relative complement of the two given sets.
  ///
  /// The result has the elements of the first set that are not in the
  /// second. The element types of the sets must unify to one type, and the
  /// operation is made after the conversion to that type.
  public static let setSubtract = CtyFunction(
    description: "Returns the relative complement of the two given sets.",
    parameters: [
      .init(name: "a", type: .set(.dynamic), accepting: .dynamicType),
      .init(name: "b", type: .set(.dynamic), accepting: .dynamicType),
    ],
    returning: setOperationReturnType,
    refineResult: refineNonNull,
    implementation: setOperation(allowUnknowns: false) { $0.subtracting($1) }
  )

  /// Returns the symmetric difference of the two given sets.
  ///
  /// The result has the elements that are in exactly one of the sets. The
  /// element types of the sets must unify to one type, and the operation is
  /// made after the conversion to that type.
  public static let setSymmetricDifference = CtyFunction(
    description: "Returns the symmetric difference of the two given sets.",
    parameters: [firstSet],
    variadicParameter: otherSets,
    returning: setOperationReturnType,
    refineResult: refineNonNull,
    implementation: setOperation(allowUnknowns: false) { $0.symmetricDifference($1) }
  )

  private static let firstSet = CtyFunction.Parameter(
    name: "first_set", type: .set(.dynamic), accepting: .dynamicType)

  private static let otherSets = CtyFunction.Parameter(
    name: "other_sets", type: .set(.dynamic), accepting: .dynamicType)

  private static let setOperationReturnType: CtyFunction.TypeFunction = { args in
    var elementTypes: [CtyType] = []
    for arg in args {
      let type = arg.type.elementType
      // An empty set of the dynamic type converts to any other set
      // type, so it does not take part in the unification.
      if arg.isKnown && arg.elementCount == 0 && type == .dynamic {
        continue
      }
      elementTypes.append(type)
    }
    // If all the sets were skipped, the result is a set of the dynamic
    // type too.
    if elementTypes.isEmpty {
      return .set(.dynamic)
    }
    guard let (elementType, _) = CtyType.unified(elementTypes, allowing: .valueDependent) else {
      throw CtyError("given sets must all have compatible element types")
    }
    return .set(elementType)
  }

  private static func setOperation(
    allowUnknowns: Bool, _ operation: @escaping @Sendable (CtyValueSet, CtyValueSet) -> CtyValueSet
  ) -> CtyFunction.Implementation {
    { args, returnType in
      let first: CtyValue
      do {
        first = try args[0].converted(to: returnType)
      } catch {
        throw CtyFunction.ArgumentError(index: 0, error)
      }
      // Without all the elements, these operations cannot give a correct
      // result: an unknown element can turn out to equal a known one.
      if !allowUnknowns && !first.isWhollyKnown {
        return .unknown(returnType)
      }
      var set = first.setValue
      for (i, arg) in args.dropFirst().enumerated() {
        let converted: CtyValue
        do {
          converted = try arg.converted(to: returnType)
        } catch {
          throw CtyFunction.ArgumentError(index: i + 1, error)
        }
        if !allowUnknowns && !converted.isWhollyKnown {
          return .unknown(returnType)
        }
        set = operation(set, converted.setValue)
      }
      return .set(set)
    }
  }
}
