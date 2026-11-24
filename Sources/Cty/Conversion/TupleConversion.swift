extension CtyConvert {
  /// The conversion of a tuple type to a tuple type with the same number
  /// of elements, where each element has a conversion.
  ///
  /// The conversion is the same in safe and unsafe modes, but the mode
  /// applies to the conversions of the elements.
  static func conversionTupleToTuple(_ source: CtyType, _ target: CtyType, unsafe: Bool)
    -> Trampoline<Plan?>
  {
    let sourceTypes = source.tupleElementTypes
    let targetTypes = target.tupleElementTypes
    guard sourceTypes.count == targetTypes.count else { return .value(nil) }

    var conversions: [ConversionNode?] = []
    return Trampoline.allSatisfy(targetTypes.indices) { index in
      if sourceTypes[index] == targetTypes[index] {
        conversions.append(nil)
        return .value(true)
      }
      return getConversion(sourceTypes[index], targetTypes[index], unsafe: unsafe).map {
        conversions.append($0)
        return $0 != nil
      }
    }.map { found in found ? (.tupleToTuple, conversions) : nil }
  }

  static func tupleToTuple(_ node: ConversionNode, _ value: CtyValue, at path: PathLink?)
    -> Deferred<CtyValue>
  {
    let elements = Array(value.elements)
    var results: [CtyValue] = []
    return Deferred.forEach(elements.enumerated()) { index, entry in
      let element = entry.value
      guard let conversion = node.children[index] else {
        results.append(element)
        return .value(())
      }
      return apply(conversion, to: element, at: PathLink(path, .index(.number(index)))).map {
        results.append($0)
      }
    }.map { .tuple(results) }
  }
}
