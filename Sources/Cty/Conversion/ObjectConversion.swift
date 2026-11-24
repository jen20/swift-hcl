extension CtyConvert {
  /// The conversion of an object type to an object type whose attributes
  /// are a subset of its attributes, each with a conversion.
  ///
  /// An optional attribute of the target type can be absent from the
  /// source type. The result then has a null value for it. The conversion
  /// is the same in safe and unsafe modes, but the mode applies to the
  /// conversions of the attributes.
  static func conversionObjectToObject(_ source: CtyType, _ target: CtyType, unsafe: Bool)
    -> Trampoline<Plan?>
  {
    let sourceTypes = source.attributeTypes
    let targetAttributes = sortedAttributes(target)
    let optional = target.optionalAttributes
    var names: [String] = []
    var conversions: [ConversionNode?] = []

    return Trampoline.allSatisfy(targetAttributes) { name, targetType in
      guard let sourceType = sourceTypes[name] else {
        // A missing optional attribute gets a null value later. A missing
        // required attribute means there is no conversion.
        return .value(optional.contains(name))
      }
      if sourceType == targetType {
        // No conversion, but the attribute is in the result.
        names.append(name)
        conversions.append(nil)
        return .value(true)
      }
      return getConversion(sourceType, targetType, unsafe: unsafe).map { conversion in
        guard let conversion else { return false }
        names.append(name)
        conversions.append(conversion)
        return true
      }
    }.map { found in
      found ? (.objectToObject(outType: target, names: names), conversions) : nil
    }
  }

  static func objectToObject(
    _ node: ConversionNode, _ target: CtyType, _ names: [String], _ value: CtyValue,
    at path: PathLink?
  ) -> Deferred<CtyValue> {
    let conversionIndex = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
    let attributes = Array(value.elements)
    var results: [String: CtyValue] = [:]

    return Deferred.forEach(attributes) { key, value in
      let name = key.stringValue
      guard let conversionAt = conversionIndex[name] else { return .value(()) }
      let converted: Deferred<CtyValue>
      if let conversion = node.children[conversionAt] {
        converted = apply(conversion, to: value, at: PathLink(path, .attribute(name)))
      } else {
        converted = .value(value)
      }
      return converted.map { result in
        // A null value has no optional attributes in its type.
        results[name] = result.isNull ? .null(result.type.withoutOptionalAttributes()) : result
      }
    }.map {
      for name in target.optionalAttributes where results[name] == nil {
        results[name] = .null(target.attributeType(name).withoutOptionalAttributes())
      }
      return .object(results)
    }
  }
}
