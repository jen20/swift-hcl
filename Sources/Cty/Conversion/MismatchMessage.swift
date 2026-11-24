// The message for a nested type has a prefix in
// front of it. Here the prefixes collect in a loop, so that a deep type
// costs neither stack nor a copy of the message at each level. This walks
// the attributes of an object type in the order of their names.

extension CtyType {
  /// The reason why values of this type do not convert to the other type,
  /// in English.
  ///
  /// It does not try a conversion, so use it after a conversion fails, to
  /// report the failure to a user. The text is confusing if this type
  /// converts to the other. ``CtyValue/converted(to:)`` uses it for its
  /// errors.
  ///
  /// It is like ``conformanceErrors(to:)``, but its messages are about the
  /// conversion rules.
  public func conversionFailureReason(to target: CtyType) -> String {
    CtyConvert.mismatchMessageDeferred(self, target).run()
  }
}

extension CtyConvert {
  /// The result of one level of the message: the whole rest of the
  /// message, or a prefix and the types of the nested message.
  private enum MismatchPart {
    case message(String)
    case nested(prefix: String, got: CtyType, want: CtyType)
  }

  static func mismatchMessageDeferred(_ got: CtyType, _ want: CtyType) -> Trampoline<String> {
    var message = ""
    func level(_ got: CtyType, _ want: CtyType) -> Trampoline<String> {
      mismatchPart(got, want).then { part in
        switch part {
        case .message(let text):
          message += text
          return .value(message)
        case .nested(let prefix, let got, let want):
          message += prefix
          return level(got, want)
        }
      }
    }
    return level(got, want)
  }

  private static func mismatchPart(_ got: CtyType, _ want: CtyType) -> Trampoline<MismatchPart> {
    .later {
      switch (got.kind, want.kind) {
      case (.object(let gotObject), .object(let wantObject)):
        // Two object types can differ in their attributes.
        return mismatchMessageObjects(gotObject, wantObject)

      case (.tuple, .list(.dynamic)):
        // The elements of the tuple have no common type.
        return .value(.message("all list elements must have the same type"))
      case (.tuple, .set(.dynamic)):
        return .value(.message("all set elements must have the same type"))
      case (.object, .map(.dynamic)):
        return .value(.message("all map elements must have the same type"))

      case (.tuple(let types), .list(let element)), (.tuple(let types), .set(let element)):
        let parts = types.enumerated().map { ("element \($0): ", $1) }
        return mismatchMessageElements(parts, element)
      case (.object(let object), .map(let element)):
        let parts = object.sortedAttributes.map { ("element \(quoteString($0)): ", $1) }
        return mismatchMessageElements(parts, element)

      // The kinds match well enough, so the element types differ.
      case (.list(let gotElement), .list(let wantElement)),
        (.set(let gotElement), .list(let wantElement)):
        return .value(
          .nested(prefix: "incorrect list element type: ", got: gotElement, want: wantElement))
      case (.list(let gotElement), .set(let wantElement)),
        (.set(let gotElement), .set(let wantElement)):
        return .value(
          .nested(prefix: "incorrect set element type: ", got: gotElement, want: wantElement))
      case (.map(let gotElement), .map(let wantElement)):
        return .value(
          .nested(prefix: "incorrect map element type: ", got: gotElement, want: wantElement))

      // A collection of the wrong kind.
      case (.list, .map), (.set, .map), (.map, .list), (.map, .set),
        (.tuple, .map), (.object, .list), (.object, .set):
        return .value(.message(want.friendlyNameForConstraint + " required"))

      // All primitive types convert to string, and no conversion exists
      // between bool and number. A structural type and a type of another
      // kind have clear names. So naming both types is clear, such as
      // "string required, but have tuple".
      case (_, .string), (.number, .bool), (.bool, .number), (.tuple, .object):
        return .value(.message("\(want.friendlyName) required, but have \(got.friendlyName)"))
      case _ where got.isPrimitive != want.isPrimitive:
        return .value(.message("\(want.friendlyName) required, but have \(got.friendlyName)"))

      default:
        // With nothing better to say, say what is required. The rules of
        // string to number and string to bool are too subtle for "need X
        // but want Y", so those messages are vaguer.
        return .value(.message(want.friendlyNameForConstraint + " required"))
      }
    }
  }

  private static func mismatchMessageObjects(
    _ got: CtyType.ObjectType, _ want: CtyType.ObjectType
  ) -> Trampoline<MismatchPart> {
    // The conversion rules allow `got` to have more attributes than
    // `want`. Missing attributes come first. Otherwise the message is about
    // one attribute that does not conform, and an unsafe mismatch is more
    // serious than a safe one.
    let wantAttributes = want.sortedAttributes
    var missing: [String] = []
    var unsafeMismatch: MismatchPart?
    var safeMismatch: MismatchPart?

    return Trampoline.forEach(wantAttributes) { name, wantType in
      guard let gotType = got[name] else {
        if !want.optionalAttributes.contains(name) { missing.append(name) }
        return .done
      }
      // An exact match is no problem. With an unsafe mismatch found
      // already, look no further.
      if gotType == wantType || unsafeMismatch != nil { return .done }
      let nested = MismatchPart.nested(
        prefix: "attribute \(quoteString(name)): ", got: gotType, want: wantType)
      return getConversion(gotType, wantType, unsafe: true).then { conversion in
        if conversion == nil { unsafeMismatch = nested }
        if safeMismatch != nil { return .done }
        return getConversion(gotType, wantType, unsafe: false).map { conversion in
          if conversion == nil { safeMismatch = nested }
        }
      }
    }.map {
      if !missing.isEmpty {
        missing.sort(by: utf8Less)
        switch missing.count {
        case 1:
          return .message("attribute \(quoteString(missing[0])) is required")
        case 2:
          return .message(
            "attributes \(quoteString(missing[0])) and \(quoteString(missing[1])) are required")
        default:
          let list = missing.dropLast().map { quoteString($0) + ", " }.joined()
          return .message("attributes \(list)and \(quoteString(missing.last!)) are required")
        }
      }
      // There should be a mismatch here. If not, give a generic message.
      return unsafeMismatch ?? safeMismatch ?? .message("incorrect object attributes")
    }
  }

  /// The message for the attributes or elements of a structural type that
  /// must all convert to one element type.
  private static func mismatchMessageElements(
    _ parts: [(prefix: String, type: CtyType)], _ wantElement: CtyType
  ) -> Trampoline<MismatchPart> {
    var found: MismatchPart?
    return Trampoline.allSatisfy(parts) { prefix, gotElement in
      if gotElement == wantElement { return .value(true) }
      return getConversion(gotElement, wantElement, unsafe: true).map { conversion in
        // An element with a conversion is no problem.
        if conversion != nil { return true }
        found = .nested(prefix: prefix, got: gotElement, want: wantElement)
        return false
      }
    }.map { _ in
      // If all of the elements convert, give a general message.
      found ?? .message("all elements must be \(wantElement.friendlyNameForConstraint)")
    }
  }
}
