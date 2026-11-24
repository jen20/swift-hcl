import Cty

extension CtyFunction {
  /// Returns a string containing a JSON representation of the given value.
  ///
  /// If the value is not wholly known, the result is unknown, with the
  /// first character of the JSON as its prefix where the type gives it.
  public static let jsonEncode = CtyFunction(
    description: "Returns a string containing a JSON representation of the given value.",
    parameters: [
      .init(
        name: "val", type: .dynamic, accepting: [.null, .unknown, .dynamicType])
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let value = args[0]
      if !value.isWhollyKnown {
        // An unknown cannot be serialized, so the result is unknown. The
        // prefix of the string can still say whether it is valid JSON and
        // what types its result could have.
        let range = value.range
        if range.canBeNull {
          // The very first character distinguishes a null, so the result
          // can have no prefix.
          return .unknown(returnType)
        }
        let type = range.type
        return CtyValue.unknown(returnType).refined {
          if type == .string {
            $0.requirePrefix(exactly: "\"")
          } else if type.isObjectType || type.isMapType {
            $0.requirePrefix(exactly: "{")
          } else if type.isTupleType || type.isListType || type.isSetType {
            $0.requirePrefix(exactly: "[")
          }
        }
      }

      if value.isNull {
        return .string("null")
      }
      let json = try value.jsonEncoded()
      // The encoding has no space around it, as the prefixes of the unknown
      // results above assume. It is trimmed to be sure.
      return .string(String(decoding: json, as: UTF8.self).trimmingWhitespace)
    }
  )

  /// Parses the given string as JSON and returns a value corresponding to
  /// what the JSON document describes.
  ///
  /// The result has only primitive types, object types and tuple types.
  /// For an unknown string, the first character of its prefix can give
  /// the type of the result, or an error.
  public static let jsonDecode = CtyFunction(
    description:
      "Parses the given string as JSON and returns a value corresponding to what the JSON document describes.",
    parameters: [.init(name: "str", type: .string)],
    returning: { args in
      let string = args[0]
      if !string.isKnown {
        // The string cannot be parsed, but the first character of its
        // prefix can reject invalid syntax or give the type. A type is safe
        // only if every full document with this prefix gives exactly that
        // type or a syntax error.
        let prefix = (string.range.stringPrefix ?? "").trimmingWhitespace
        if let first = prefix.unicodeScalars.first {
          switch first {
          case "{", "[":
            // These start objects and arrays, but the attributes and the
            // elements are needed for a type.
            break
          case #"""#:
            // The result is a string, or the parse fails.
            return .string
          case "t", "f":
            // The result is a bool, or the parse fails.
            return .bool
          case "-", "0"..."9", ".":
            // These start the "number" production.
            return .number
          case "n":
            // "n" can start "null", which gives no type.
            break
          default:
            // No other character can start a JSON value.
            throw CtyFunction.ArgumentError(
              index: 0,
              message: "a JSON document cannot begin with the character \(quoteScalar(first))")
          }
        }
        return .dynamic
      }
      return try CtyType.implied(byJSON: Array(string.stringValue.utf8))
    },
    implementation: { args, returnType in
      try CtyValue(json: Array(args[0].stringValue.utf8), as: returnType)
    }
  )
}
