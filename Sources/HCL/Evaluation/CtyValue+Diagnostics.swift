import Cty

/// The index and attribute operators of the HCL language on cty values.
/// They give diagnostics in place of cty errors.
extension CtyValue {
  /// The result of the index operator of the HCL language,
  /// `collection[key]`, with its handling of null, unknown and marked values.
  ///
  /// A key that is not valid for the collection gives diagnostics, whose
  /// subject is the given range.
  public func element(at key: CtyValue, range: HCLRange?) -> HCLResult<CtyValue> {
    let collection = self
    let invalidIndex = "Invalid index"

    func failure(_ summary: String, _ detail: String) -> HCLResult<CtyValue> {
      HCLResult(
        .dynamic,
        diagnostics: [
          .error(summary, detail: detail, subject: range)
        ])
    }

    if collection.isNull {
      return failure(
        "Attempt to index null value", "This value is null, so it does not have any indices.")
    }
    if key.isNull {
      return failure(invalidIndex, "Can't use a null value as an indexing key.")
    }
    let type = collection.type
    let keyType = key.type
    if keyType == .dynamic || type == .dynamic {
      return HCLResult(CtyValue.dynamic.withSameMarks(as: collection))
    }

    let givenKey = key
    switch type.kind {
    case .list, .tuple, .map:
      let isSequence = !type.isMapType
      let wantType: CtyType = isSequence ? .number : .string
      let key: CtyValue
      switch convertKey(givenKey, to: wantType) {
      case .success(let converted):
        key = converted
      case .failure(let error):
        return failure(
          invalidIndex,
          "The given key does not identify an element in this collection value: \(error.message).")
      }

      // The marks of the hasIndex result are dropped, so that a marked list,
      // tuple or map can be traversed as a marked object can.
      let has = collection.hasElement(at: key).unmarked().value
      if !has.isKnown {
        // The elements of a tuple can have different types.
        let elementType = type.isTupleType ? .dynamic : type.elementType
        return HCLResult(CtyValue.unknown(elementType).withSameMarks(as: collection))
      }
      if !has.boolValue {
        if isSequence && key.type == .number && key.isKnown && !key.isNull {
          // The marks can mean that the number is secret, so the messages
          // never show it.
          let key = key.unmarked().value
          let text = key.decimalString
          if text.contains(".") || text.hasSuffix("Inf") {
            // A fractional index usually comes from division, which is not
            // integer division in HCL.
            return failure(
              invalidIndex,
              "The given key does not identify an element in this collection value: indexing a sequence requires a whole number, but the given index has a fractional part."
            )
          }
          if key.isLess(than: .zero).boolValue {
            // HCL does not count negative indexes from the end, to give
            // better feedback for an index that is calculated wrongly.
            return failure(
              invalidIndex,
              "The given key does not identify an element in this collection value: a negative number is not a valid index for a sequence."
            )
          }
          let length = collection.length
          if length.isKnown && !length.isMarked {
            if key.isLessThanOrEqual(to: length).boolValue {
              if length.intValue == 0 {
                return failure(
                  invalidIndex,
                  "The given key does not identify an element in this collection value: the collection has no elements."
                )
              }
              return failure(
                invalidIndex,
                "The given key does not identify an element in this collection value: the given index is greater than or equal to the length of the collection."
              )
            }
          }
        }

        // Any other case gets a generic message.
        return failure(
          invalidIndex, "The given key does not identify an element in this collection value.")
      }

      return HCLResult(collection.element(at: key))

    case .object(let objectType):
      let wasNumber = givenKey.type == .number
      var key: CtyValue
      switch convertKey(givenKey, to: .string) {
      case .success(let converted):
        key = converted
      case .failure(let error):
        return failure(
          invalidIndex,
          "The given key does not identify an element in this collection value: \(error.message).")
      }
      if !key.isKnown {
        return HCLResult(CtyValue.dynamic.withSameMarks(as: collection))
      }

      key = key.unmarked().value
      let attributeName = key.stringValue

      guard let attributeType = objectType[attributeName] else {
        // An attribute whose name is digits can be looked up with a number,
        // so this is only an addendum to the error.
        let suggestion =
          wasNumber
          ? " An object only supports looking up attributes by name, not by numeric index." : ""
        return failure(
          invalidIndex,
          "The given key does not identify an element in this collection value.\(suggestion)")
      }

      if !collection.isKnown {
        return HCLResult(CtyValue.unknown(attributeType).withSameMarks(as: collection))
      }

      return HCLResult(collection.attribute(named: attributeName))

    case .set:
      return failure(
        invalidIndex,
        "Elements of a set are identified only by their value and don't have any separate index or key to select with, so it's only possible to perform operations across all elements of the set."
      )

    case .bool, .number, .string, .dynamic, .capsule:
      return failure(invalidIndex, "This value does not have any indices.")
    }
  }

  /// The result of the attribute access of the HCL language, `object.name`,
  /// with its handling of null, unknown and marked values.
  ///
  /// An attribute that the value does not have gives diagnostics, whose
  /// subject is the given range.
  public func attribute(named name: String, range: HCLRange?) -> HCLResult<CtyValue> {
    let object = self
    func failure(_ summary: String, _ detail: String) -> HCLResult<CtyValue> {
      HCLResult(
        .dynamic,
        diagnostics: [
          .error(summary, detail: detail, subject: range)
        ])
    }

    if object.isNull {
      return failure(
        "Attempt to get attribute from null value",
        "This value is null, so it does not have any attributes.")
    }

    let unsupportedAttribute = "Unsupported attribute"

    let type = object.type
    switch type.kind {
    case .object(let objectType):
      guard let attributeType = objectType[name] else {
        return failure(
          unsupportedAttribute, "This object does not have an attribute named \(quoteString(name))."
        )
      }
      if !object.isKnown {
        return HCLResult(CtyValue.unknown(attributeType).withSameMarks(as: object))
      }
      return HCLResult(object.attribute(named: name))

    case .map(let elementType):
      if !object.isKnown {
        return HCLResult(CtyValue.unknown(elementType).withSameMarks(as: object))
      }
      let key = CtyValue.string(name)
      // The marks of the hasIndex result are dropped, so that a marked map
      // can be traversed as a marked object can.
      let has = object.hasElement(at: key).unmarked().value
      if !has.boolValue {
        return failure(
          "Missing map element",
          "This map does not have an element with the key \(quoteString(name)).")
      }
      return HCLResult(object.element(at: key))

    case .dynamic:
      return HCLResult(CtyValue.dynamic.withSameMarks(as: object))

    case .list(let elementType) where elementType.isObjectType:
      // People often try to get an attribute of a whole list of objects, so
      // these messages give hints.
      let attribute =
        elementType.hasAttribute(name)
        ? "access attribute \(quoteString(name))" : "access an attribute"
      return failure(
        unsupportedAttribute,
        "Can't access attributes on a list of objects. Did you mean to \(attribute) for a specific element of the list, or across all elements of the list?"
      )

    case .set(let elementType) where elementType.isObjectType:
      // A set has no way to select one element, so the hint is less direct.
      return failure(
        unsupportedAttribute,
        "Can't access attributes on a set of objects. Did you mean to access an attribute across all elements of the set?"
      )

    case .bool, .number, .string:
      return failure(
        unsupportedAttribute,
        "Can't access attributes on a primitive-typed value (\(type.friendlyName)).")

    case .list, .set, .tuple, .capsule:
      return failure(unsupportedAttribute, "This value does not have any attributes.")
    }
  }
}

/// The application of a cty path with the operators of the HCL language.
extension CtyPath {
  /// The result of the path from the value, with the index and attribute
  /// operations of the HCL language. Their type rules are more relaxed than
  /// those of a cty path. The first step that fails stops the walk.
  ///
  /// Diagnostics have the given range as their subject.
  public func apply(to value: CtyValue, range: HCLRange?) -> HCLResult<CtyValue> {
    var value = value
    var diagnostics = HCLDiagnostics()
    for step in self {
      let result =
        switch step {
        case .index(let key): value.element(at: key, range: range)
        case .attribute(let name): value.attribute(named: name, range: range)
        }
      diagnostics.append(contentsOf: result.diagnostics)
      if result.diagnostics.hasErrors {
        return HCLResult(.dynamic, diagnostics: diagnostics)
      }
      value = result.value
    }
    return HCLResult(value, diagnostics: diagnostics)
  }
}

/// The key converted to the type, or the text of the conversion error.
private func convertKey(_ key: CtyValue, to type: CtyType) -> Result<CtyValue, KeyConversionError> {
  do {
    return .success(try key.converted(to: type))
  } catch {
    return .failure(KeyConversionError(message: "\(error)"))
  }
}

/// The text of the error of a conversion of an index key.
private struct KeyConversionError: Error {
  let message: String
}
