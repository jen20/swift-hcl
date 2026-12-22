// Numbers are formatted as Go's fmt formats a *big.Float or a *big.Int,
// with the same output. BigNumber.FormatState holds the options of one verb.

import Cty

extension CtyFunction {
  /// Constructs a string by applying formatting verbs to a series of
  /// arguments, using a similar syntax to the C function "printf".
  ///
  /// It supports the following verbs:
  ///
  /// - `%%`: a literal percent sign, which consumes no value.
  /// - `%v`: a default formatting of the value based on type, as described
  ///   below.
  /// - `%#v`: the JSON serialization of the value.
  /// - `%t`: converts to bool, then produces "true" or "false".
  /// - `%b`: converts to number, requires an integer, and produces its
  ///   binary representation.
  /// - `%d`: converts to number, requires an integer, and produces its
  ///   decimal representation.
  /// - `%o`: converts to number, requires an integer, and produces its
  ///   octal representation.
  /// - `%x`: converts to number, requires an integer, and produces its
  ///   hexadecimal representation with lowercase letters.
  /// - `%X`: like `%x`, with uppercase letters.
  /// - `%e`: converts to number and produces scientific notation, like
  ///   -1.234456e+78.
  /// - `%E`: like `%e`, with an uppercase "E" for the exponent.
  /// - `%f`: converts to number and produces a decimal representation with
  ///   a fractional part but no exponent, like 123.456.
  /// - `%g`: `%e` for large exponents, or `%f` otherwise.
  /// - `%G`: `%E` for large exponents, or `%f` otherwise.
  /// - `%s`: converts to string and produces the characters of the string.
  /// - `%q`: converts to string and produces its JSON-quoted
  ///   representation.
  ///
  /// The default format of `%v` is `%s` for a string, `%g` for a number,
  /// `%t` for a bool and `%#v` for other values. A null value produces
  /// "null" for `%v` and `%#v`, and an error for the other verbs.
  ///
  /// A decimal number before the verb letter is the width, and a period
  /// followed by a decimal number after the width is the precision. A
  /// period with no number after it is a precision of zero. Width and
  /// precision are measured in grapheme clusters. For most values, the
  /// width is the minimum number of characters to output, padded with
  /// spaces. For strings, the precision limits the length of the input to
  /// format. For numbers, the precision is the number of places after the
  /// decimal point, or the number of significant digits for `%g` and
  /// `%G`.
  ///
  /// The flags directly after the percent sign are ` ` (leave a space where
  /// the sign of a positive number would be), `+` (always print the sign of
  /// a number), `-` (pad on the right instead of the left) and `0` (pad
  /// with zeros instead of spaces). Verbs that do not support a flag ignore
  /// it.
  ///
  /// Each verb consumes the next argument, starting with the first. A
  /// `[n]` directly before the verb letter chooses the argument with the
  /// one-based index `n`, and the following verbs continue from `n + 1`.
  ///
  /// The call fails if the format string calls for an impossible
  /// conversion, uses a verb that is not supported, or uses more or fewer
  /// arguments than are given.
  public static let format = CtyFunction(
    description:
      #"Constructs a string by applying formatting verbs to a series of arguments, using a similar syntax to the C function \"printf\"."#,
    parameters: [.init(name: "format", type: .string)],
    variadicParameter: .init(
      name: "args", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      for arg in args.dropFirst() where !arg.isWhollyKnown {
        // All nested values must be known, because the only thing to do
        // for a collection or a structural type is to print it as JSON,
        // and that needs it wholly known. A known prefix can refine the
        // result if there are literal characters before the first verb.
        let format = args[0].stringValue
        if let index = format.utf8.firstIndex(of: UInt8(ascii: "%")),
          index > format.utf8.startIndex
        {
          let prefix = String(format[..<index])
          return CtyValue.unknown(.string).refined { $0.requirePrefix(prefix) }
        }
        return .unknown(.string)
      }
      return .string(try formatted(args[0].stringValue, Array(args.dropFirst())))
    }
  )

  /// Constructs a list of strings by applying formatting verbs to a series
  /// of arguments, using a similar syntax to the C function "printf".
  ///
  /// The format is the same as for ``format``. Each list, set or tuple
  /// argument gives one value to each element of the result, in order, and
  /// these arguments must all have the same length, which is the length of
  /// the result. Each other argument is used in every element. Without
  /// arguments, the result has one element.
  public static let formatList = CtyFunction(
    description:
      #"Constructs a list of strings by applying formatting verbs to a series of arguments, using a similar syntax to the C function \"printf\"."#,
    parameters: [.init(name: "format", type: .string)],
    variadicParameter: .init(
      name: "args", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
    returning: .list(.string),
    refineResult: refineNonNull,
    implementation: { allArgs, returnType in
      let formatValue = allArgs[0]
      let args = Array(allArgs.dropFirst())

      if args.isEmpty {
        // With no arguments, this function is equivalent to format, but
        // returns a single-element list.
        return try .list(of: .string, [try format.call([formatValue])])
      }

      let formatString = formatValue.stringValue

      // Each argument is either a sequence (a list, set or tuple) to
      // iterate, or a single value. The sequences must all have the same
      // length.
      var iteration: (length: Int, argumentNumber: Int)?
      var iterators: [[CtyValue]?] = Array(repeating: nil, count: args.count)
      var singleValues: [CtyValue?] = Array(repeating: nil, count: args.count)
      var unknowns = Array(repeating: false, count: args.count)
      for (i, arg) in args.enumerated() {
        let type = arg.type
        if (type.isListType || type.isSetType || type.isTupleType) && !arg.isNull {
          if !type.isTupleType && !(arg.isKnown && arg.length.isKnown) {
            // This one cannot be iterated yet, so there is no result yet.
            unknowns[i] = true
            continue
          }
          let thisLength = arg.elementCount
          if let iteration, thisLength != iteration.length {
            throw CtyFunction.ArgumentError(
              index: i + 1,
              message:
                "argument \(i + 1) has length \(thisLength), which is inconsistent with argument \(iteration.argumentNumber) of length \(iteration.length)"
            )
          }
          iteration = iteration ?? (length: thisLength, argumentNumber: i + 1)
          if !arg.isKnown {
            // An unknown tuple came this far for the checks above, but it
            // still cannot be iterated.
            unknowns[i] = true
            continue
          }
          iterators[i] = arg.arrayValue
        } else if arg == .dynamic {
          unknowns[i] = true
        } else {
          singleValues[i] = arg
        }
      }

      if unknowns.contains(true) {
        return .unknown(returnType)
      }

      // Without sequences, there is one iteration of the single values.
      let iterationLength = iteration?.length ?? 1

      var result: [CtyValue] = []
      result.reserveCapacity(iterationLength)
      results: for iterationIndex in 0..<iterationLength {
        // The arguments of one format call.
        var formatArgs: [CtyValue] = []
        for i in args.indices {
          let value = iterators[i]?[iterationIndex] ?? singleValues[i]!
          // If an argument is unknown, this result is unknown, but the
          // other iterations can still give known values.
          if !value.isWhollyKnown {
            // All nested values must be known, because a collection or a
            // structural type prints as JSON.
            result.append(CtyValue.unknown(.string).refinedAsNotNull())
            continue results
          }
          formatArgs.append(value)
        }

        do {
          result.append(.string(try formatted(formatString, formatArgs)))
        } catch {
          let message = (error as? CtyFunction.ArgumentError)?.message ?? "\(error)"
          throw CtyError("error on format iteration \(iterationIndex): \(message)")
        }
      }

      return try .list(of: .string, result)
    }
  )
}

extension CtyFunction {
  /// The text of the arguments in the format.
  fileprivate static func formatted(_ format: String, _ arguments: [CtyValue]) throws -> String {
    var scanner = FormatScanner(format)
    var output: [UInt8] = []
    var usedArguments: Int64 = 0
    while let part = try scanner.next() {
      switch part {
      case .literal(let bytes):
        output += bytes
      case .verb(let verb):
        usedArguments = Swift.max(usedArguments, verb.argumentNumber)
        output += try formatted(verb, arguments).utf8
      }
    }

    // An argument that the format does not use is probably a mistake.
    if usedArguments < arguments.count {
      throw ArgumentError(
        index: Int(usedArguments) + 1,
        message: usedArguments == 0
          ? "too many arguments; no verbs in format string"
          : "too many arguments; only \(usedArguments) used by format string")
    }
    return String(decoding: output, as: UTF8.self)
  }

  /// The text of the argument that the verb selects.
  private static func formatted(_ verb: FormatVerb, _ arguments: [CtyValue]) throws -> String {
    guard verb.argumentNumber <= arguments.count else {
      throw CtyError(
        "not enough arguments for \(quoteString(verb.text)) at \(verb.offset): need index \(verb.argumentNumber) but have \(arguments.count) total"
      )
    }
    guard verb.argumentNumber > 0 else {
      // The number wrapped around.
      throw CtyError("argument index too large in \(quoteString(verb.text)) at \(verb.offset)")
    }
    let argument = arguments[Int(verb.argumentNumber - 1)]

    if verb.mode != "v" && argument.isNull {
      throw unsupportedValue(verb, "null value cannot be formatted")
    }

    switch verb.mode {
    case "v":
      return try formattedAsIs(verb, argument)
    case "t":
      return try converted(argument, to: .bool, verb).boolValue ? "true" : "false"
    case "b", "d", "o", "x", "X":
      let number = try converted(argument, to: .number, verb).bigFloatValue
      guard number.isInteger, let integer = number.integer else {
        throw unsupportedValue(verb, "an integer is required")
      }
      return verb.isTooLargeForNumbers
        ? tooLarge("*big.Int", integer.formatted("v", BigNumber.FormatState()))
        : integer.formatted(verb.mode, verb.options)
    case "e", "E", "f", "g", "G":
      let number = try converted(argument, to: .number, verb).bigFloatValue
      return verb.isTooLargeForNumbers
        ? tooLarge("*big.Float", number.formatted("v", BigNumber.FormatState()))
        : number.formatted(verb.mode, verb.options)
    case "s", "q":
      // The precision counts characters. A precision of zero has no effect.
      var string = try converted(argument, to: .string, verb).stringValue
      if let precision = verb.options.precision, precision > 0 {
        string = String(string.prefix(precision))
      }
      if verb.mode == "q" {
        let json = try CtyValue.string(string).jsonEncoded(as: .string)
        string = String(decoding: json, as: UTF8.self)
      }
      return try padded(string, verb)
    default:
      throw CtyError(
        "unsupported format verb '\(verb.mode)' in \(quoteString(verb.text)) at offset \(verb.offset)"
      )
    }
  }

  private static func formattedAsIs(_ verb: FormatVerb, _ argument: CtyValue) throws -> String {
    // Without the # flag, a string and a number do not print as JSON.
    if !verb.options.sharp && !argument.isNull {
      if argument.type == .string {
        return try padded(argument.stringValue, verb)
      }
      if argument.type == .number {
        return try padded(
          argument.bigFloatValue.formatted("v", BigNumber.FormatState()), verb)
      }
    }
    let json: [UInt8]
    do {
      json = try argument.jsonEncoded()
    } catch {
      throw unsupportedValue(verb, "\(error)")
    }
    return try padded(String(decoding: json, as: UTF8.self), verb)
  }

  private static func converted(
    _ argument: CtyValue, to type: CtyType, _ verb: FormatVerb
  ) throws(CtyError) -> CtyValue {
    do {
      return try argument.converted(to: type)
    } catch {
      throw unsupportedValue(verb, "\(error)")
    }
  }

  private static func unsupportedValue(_ verb: FormatVerb, _ reason: String) -> CtyError {
    CtyError("unsupported value for \(quoteString(verb.text)) at \(verb.offset): \(reason)")
  }

  /// The text that Go gives for a number if the width or the precision is
  /// too large. Configuration that works with Go gives the same text here.
  private static func tooLarge(_ goType: String, _ number: String) -> String {
    "%!(NOVERB)%!(EXTRA \(goType)=\(number))"
  }

  /// The text padded to the width of the verb, in characters.
  private static func padded(_ text: String, _ verb: FormatVerb) throws(CtyError) -> String {
    guard let width = verb.options.width else { return text }
    let length = text.count
    guard length < width else { return text }
    // No computer has memory for a text of this length. If `Int` has 32
    // bits, the limit is `Int.max`.
    guard width < Int(clamping: Int64(1) << 47) else {
      throw CtyError("width too large in \(quoteString(verb.text)) at \(verb.offset)")
    }
    let padding = String(repeating: verb.options.zero ? "0" : " ", count: width - length)
    return verb.options.minus ? text + padding : padding + text
  }
}
