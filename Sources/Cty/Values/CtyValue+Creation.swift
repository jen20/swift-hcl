import Foundation

extension CtyValue {
  /// A value of type bool.
  public static func bool(_ value: Bool) -> CtyValue {
    value ? .true : .false
  }

  /// A value of type number that is equal to the integer.
  public static func number(_ value: some BinaryInteger) -> CtyValue {
    if let value = Int64(exactly: value) { return CtyValue(number: BigNumber.Float(value)) }
    if let value = UInt64(exactly: value) { return CtyValue(number: BigNumber.Float(value)) }
    // The description of an integer is decimal text, which number(parsing:)
    // accepts.
    return try! number(parsing: String(value))
  }

  /// A value of type number that is equal to the float.
  ///
  /// The number keeps the binary value of the float, with its 53 bits of
  /// precision. It equals the number of the shortest decimal text of the
  /// float, because cty compares numbers by that text.
  ///
  /// - Precondition: `value` is not a NaN, because cty has no NaN. Use
  ///   ``number(exactly:)-(Double)`` for a value that can be one.
  public static func number(_ value: Double) -> CtyValue {
    precondition(!value.isNaN, "cty has no NaN")
    return CtyValue(number: BigNumber.Float(value))
  }

  /// A value of type number that is equal to the float, or `nil` if it is a
  /// NaN, which cty does not have.
  public static func number(exactly value: Double) -> CtyValue? {
    value.isNaN ? nil : number(value)
  }

  /// A value of type number that is equal to the decimal.
  ///
  /// - Precondition: `value` is not a NaN, because cty has no NaN. Use
  ///   ``number(exactly:)-(Decimal)`` for a value that can be one.
  public static func number(_ value: Decimal) -> CtyValue {
    precondition(!value.isNaN, "cty has no NaN")
    // The description of a Decimal is plain decimal text, which
    // number(parsing:) accepts.
    return try! number(parsing: value.description)
  }

  /// A value of type number that is equal to the decimal, or `nil` if it is
  /// a NaN, which cty does not have.
  public static func number(exactly value: Decimal) -> CtyValue? {
    value.isNaN ? nil : number(value)
  }

  /// A value of type number from decimal text, such as `"12.5"` or
  /// `"-1e3"`.
  ///
  /// The text is an optional sign, then decimal digits with an optional
  /// radix point, then an optional exponent with `e` or `E`. `inf` and
  /// `Inf`, with an optional sign, are the infinities. A binary exponent
  /// with `p` or `P` is also accepted.
  ///
  /// The number has 512 bits of precision by default, rounded to nearest
  /// even. A
  /// decimal fraction that recurs in binary is cut to that precision.
  /// That is more than the precision of a `Double`, so `number(0.1)` and
  /// `number(parsing: "0.1")` are different binary values. They are equal
  /// in cty, because cty compares numbers by their shortest decimal text.
  /// Make numbers from text with this function only, so that the same text
  /// always gives the same number.
  ///
  /// - Parameters:
  ///   - text: The text of the number.
  ///   - precision: The number of bits of precision. Use the default for a
  ///     number from a configuration.
  /// - Throws: ``CtyError`` if the text is not a number.
  /// - Precondition: The precision is greater than zero.
  public static func number(
    parsing text: String, precision: Int = 512
  ) throws(CtyError) -> CtyValue {
    precondition(precision > 0, "the precision of a number must be greater than zero")
    do {
      return CtyValue(
        number: try BigNumber.Float.parse(text, precision: precision))
    } catch {
      throw CtyError("a number is required")
    }
  }

  init(number: BigNumber.Float) {
    self.init(type: .number, storage: .number(number))
  }

  /// A value of type number with a big float, as it is.
  package static func number(_ value: BigNumber.Float) -> CtyValue {
    CtyValue(number: value)
  }

  /// A value of type string.
  ///
  /// cty normalizes the string to Unicode Normalization Form C, so
  /// ``stringValue`` can give back other Unicode scalars than the ones you
  /// put in.
  public static func string(_ value: String) -> CtyValue {
    CtyValue(type: .string, storage: .string(normalizedString(value)))
  }
}

extension CtyValue {
  /// A value of an object type, whose attributes are the given values.
  ///
  /// The attribute names are normalized as strings are.
  public static func object(_ attributes: [String: CtyValue]) -> CtyValue {
    var types: [String: CtyType] = [:]
    var storages: [String: Storage] = [:]
    types.reserveCapacity(attributes.count)
    storages.reserveCapacity(attributes.count)
    for (name, value) in attributes {
      let name = normalizedString(name)
      types[name] = value.type
      storages[name] = value.storage
    }
    return CtyValue(type: .object(types), storage: .compound(ValueNode(.attributes(storages))))
  }

  /// The only known, non-null value of the empty object type.
  public static let emptyObject = CtyValue.object([:])

  /// A value of a tuple type, whose elements are the given values.
  public static func tuple(_ elements: [CtyValue]) -> CtyValue {
    CtyValue(
      type: .tuple(elements.map(\.type)),
      storage: .compound(ValueNode(.elements(elements.map(\.storage)))))
  }

  /// The only known, non-null value of the empty tuple type.
  public static let emptyTuple = CtyValue.tuple([])

  /// The one element type of the values: the type of the first value that
  /// is not of the dynamic type, or the dynamic type. A
  /// failure if two such values have different types.
  ///
  /// The failure holds the first two types that differ, for the message of
  /// the error.
  private static func elementType(of values: some Sequence<CtyValue>) -> Result<
    CtyType, InconsistentTypes
  > {
    var elementType = CtyType.dynamic
    for value in values {
      if elementType == .dynamic {
        elementType = value.type
      } else if value.type != .dynamic && elementType != value.type {
        return .failure(InconsistentTypes(first: elementType, second: value.type))
      }
    }
    return .success(elementType)
  }

  private struct InconsistentTypes: Error {
    let first: CtyType
    let second: CtyType

    func message(_ kind: String) -> String {
      "inconsistent \(kind) element types (\(first) then \(second))"
    }
  }

  /// Throws if a value is neither of the element type nor of the dynamic
  /// type.
  private static func checkElementTypes(
    _ values: some Sequence<CtyValue>, _ elementType: CtyType, _ kind: String
  ) throws(CtyError) {
    for value in values where value.type != elementType && value.type != .dynamic {
      throw CtyError(InconsistentTypes(first: elementType, second: value.type).message(kind))
    }
  }

  /// The element type of a collection of the values: the type of the
  /// first value that is not of the dynamic type. If there is no
  /// such value, the given type, which is found only then.
  ///
  /// The element types of a collection built from data come from its
  /// elements, as a type such as `list(dynamic)` asks for any
  /// one element type.
  static func elementType(
    of values: some Sequence<CtyValue>, otherwise type: @autoclosure () -> CtyType
  ) -> CtyType {
    values.first { $0.type != .dynamic }?.type ?? type()
  }

  /// The element type of the values, for a collection of the given kind.
  ///
  /// - Throws: ``CtyError`` if there are no values, or the values have
  ///   different types.
  private static func inferredElementType(
    of values: some Collection<CtyValue>, _ kind: String
  ) throws(CtyError) -> CtyType {
    guard !values.isEmpty else {
      throw CtyError("no element type for an empty \(kind); use \(kind)(of:_:)")
    }
    switch elementType(of: values) {
    case .success(let type): return type
    case .failure(let error): throw CtyError(error.message(kind))
    }
  }

  /// A value of a list type, whose elements are the given values.
  ///
  /// The element type is the type of the values. A value of the dynamic
  /// type takes the element type of the others.
  ///
  /// - Throws: ``CtyError`` if there are no values, as they give no
  ///   element type, or if the values have different types. Use
  ///   ``list(of:_:)`` to give the element type.
  public static func list(_ elements: [CtyValue]) throws(CtyError) -> CtyValue {
    let elementType = try inferredElementType(of: elements, "list")
    return CtyValue(
      type: .list(elementType), storage: .compound(ValueNode(.elements(elements.map(\.storage)))))
  }

  /// A value of a list type with the given element type, whose elements
  /// are the given values. There can be no values.
  ///
  /// Each value must be of the element type, or of the dynamic
  /// type. Unknown and marked values are elements as they are.
  ///
  /// - Throws: ``CtyError`` if a value is of another type.
  public static func list(of elementType: CtyType, _ elements: [CtyValue]) throws(CtyError)
    -> CtyValue
  {
    try checkElementTypes(elements, elementType, "list")
    return CtyValue(
      type: .list(elementType), storage: .compound(ValueNode(.elements(elements.map(\.storage)))))
  }

  /// An empty list of the given element type.
  public static func emptyList(of elementType: CtyType) -> CtyValue {
    CtyValue(type: .list(elementType), storage: .compound(ValueNode(.elements([]))))
  }

  /// A value of a map type, whose elements are the given values.
  ///
  /// The element type is the type of the values. A value of the dynamic
  /// type takes the element type of the others. The keys are
  /// normalized as strings are.
  ///
  /// - Throws: ``CtyError`` if there are no values, as they give no
  ///   element type, or if the values have different types. The error
  ///   names the first two types that differ, in the order of the keys.
  ///   Use ``map(of:_:)`` to give the element type.
  public static func map(_ elements: [String: CtyValue]) throws(CtyError) -> CtyValue {
    try inKeyOrderOnError(elements) { values throws(CtyError) in
      makeMap(try inferredElementType(of: values, "map"), elements)
    }
  }

  /// The values of the elements of a map in the order of their keys. The
  /// element type of a map, and an error that names two element types,
  /// come from the values in this order, so that they do not depend on the
  /// order of a dictionary.
  static func valuesInKeyOrder(_ elements: [String: CtyValue]) -> [CtyValue] {
    elements.sortedByUTF8().map(\.value)
  }

  /// The result of the body for the values of the map elements. If the
  /// body throws, it runs again on the values in the order of their keys,
  /// so that the error does not depend on the order of the dictionary.
  /// Sorting only for an error keeps the keys of a valid map unsorted.
  private static func inKeyOrderOnError<Result>(
    _ elements: [String: CtyValue],
    _ body: ([CtyValue]) throws(CtyError) -> Result
  ) throws(CtyError) -> Result {
    do {
      return try body(Array(elements.values))
    } catch {
      return try body(valuesInKeyOrder(elements))
    }
  }

  /// A value of a map type with the given element type, whose elements
  /// are the given values. There can be no values.
  ///
  /// Each value must be of the element type, or of the dynamic
  /// type. Unknown and marked values are elements as they are. The
  /// keys are normalized as strings are.
  ///
  /// - Throws: ``CtyError`` if a value is of another type.
  public static func map(of elementType: CtyType, _ elements: [String: CtyValue])
    throws(CtyError) -> CtyValue
  {
    try inKeyOrderOnError(elements) { values throws(CtyError) in
      try checkElementTypes(values, elementType, "map")
    }
    return makeMap(elementType, elements)
  }

  private static func makeMap(_ elementType: CtyType, _ elements: [String: CtyValue]) -> CtyValue {
    var storages: [String: Storage] = [:]
    storages.reserveCapacity(elements.count)
    for (key, value) in elements {
      storages[normalizedString(key)] = value.storage
    }
    return CtyValue(type: .map(elementType), storage: .compound(ValueNode(.attributes(storages))))
  }

  /// An empty map of the given element type.
  public static func emptyMap(of elementType: CtyType) -> CtyValue {
    CtyValue(type: .map(elementType), storage: .compound(ValueNode(.attributes([:]))))
  }

  /// A value of a set type, whose elements are the given values.
  ///
  /// The element type is the type of the values. A value of the dynamic
  /// type takes the element type of the others. Equal values are one
  /// element.
  ///
  /// The elements of a set cannot have marks. The set takes the marks of
  /// the values, at any depth, and its elements are the values without
  /// them.
  ///
  /// - Throws: ``CtyError`` if there are no values, as they give no
  ///   element type, or if the values have different types. Use
  ///   ``set(of:_:)`` to give the element type.
  public static func set(_ elements: [CtyValue]) throws(CtyError) -> CtyValue {
    let (elements, markSets) = unmarkedDeep(elements)
    return makeSet(try inferredElementType(of: elements, "set"), elements, markSets)
  }

  /// A value of a set type with the given element type, whose elements
  /// are the given values. There can be no values.
  ///
  /// Each value must be of the element type, or of the dynamic
  /// type. Unknown values are elements as they are. Equal values
  /// are one element.
  ///
  /// The elements of a set cannot have marks. The set takes the marks of
  /// the values, at any depth, and its elements are the values without
  /// them.
  ///
  /// - Throws: ``CtyError`` if a value is of another type.
  public static func set(of elementType: CtyType, _ elements: [CtyValue]) throws(CtyError)
    -> CtyValue
  {
    try checkElementTypes(elements, elementType, "set")
    let (elements, markSets) = unmarkedDeep(elements)
    return makeSet(elementType, elements, markSets)
  }

  private static func makeSet(
    _ elementType: CtyType, _ elements: [CtyValue], _ markSets: [CtyValueMarks]
  ) -> CtyValue {
    let set = CtySet.Set(rules: SetRules(type: elementType), values: elements.map(\.storage))
    return CtyValue(type: .set(elementType), storage: .compound(ValueNode(.set(set))))
      .withMarks(markSets)
  }

  /// The values without their marks at any depth, and the marks of each
  /// value that has some.
  private static func unmarkedDeep(_ values: [CtyValue]) -> (
    values: [CtyValue], markSets: [CtyValueMarks]
  ) {
    var markSets: [CtyValueMarks] = []
    let values = values.map { value in
      let (unmarked, marks) = value.unmarked(.recursive)
      if !marks.isEmpty { markSets.append(marks) }
      return unmarked
    }
    return (values, markSets)
  }

  /// A value of a set type, with the values of the value set. Its element
  /// type is the element type of the value set.
  public static func set(_ values: CtyValueSet) -> CtyValue {
    CtyValue(type: .set(values.elementType), storage: .compound(ValueNode(.set(values.members))))
  }

  /// An empty set of the given element type.
  public static func emptySet(of elementType: CtyType) -> CtyValue {
    CtyValue(
      type: .set(elementType),
      storage: .compound(ValueNode(.set(CtySet.Set(rules: SetRules(type: elementType))))))
  }

  /// A value of a capsule type, which encapsulates the given value.
  ///
  /// Two values of a capsule type without ``CtyCapsuleOperations/rawEquals`` are
  /// equal if they encapsulate the same object. Encapsulate an
  /// instance of a class to compare by identity.
  /// A value without an identity, such as a struct, is
  /// equal only to the capsule value that encapsulated it, and to its
  /// copies.
  ///
  /// - Precondition: The type is a capsule type, and the value is of its
  ///   native type.
  package static func capsule(_ type: CtyType, _ value: any Sendable) -> CtyValue {
    let node = type.capsuleNode("not a capsule type")
    precondition(
      node.isNative(value), "the value is not of the Swift type of the capsule type")
    return CtyValue(type: type, storage: .capsule(CapsuleBox(value)))
  }
}
