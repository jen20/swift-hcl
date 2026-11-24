import Cty

extension HCLJSON {
  /// Parses the source as one JSON value. Diagnostics report extra data
  /// after the value.
  static func parseFileContent(
    _ source: [UInt8], filename: String, start: HCLPosition
  ) -> (tree: Tree, root: Node, diagnostics: HCLDiagnostics) {
    var parser = Parser(Peeker(scan(source, filename: filename, start: start)))
    let root = parser.parseValue()
    if parser.diagnostics.isEmpty && parser.peeker.peek().type != .endOfFile {
      parser.diagnostics.append(
        .error(
          "Extraneous data after value",
          detail: "Extra characters appear after the JSON value.",
          subject: parser.peeker.peek().range))
    }
    let tree = Tree(parser.nodes)
    return (tree, tree.nodes[root], parser.diagnostics)
  }

  private struct Parser {
    var peeker: Peeker
    var nodes: [Node] = []
    /// The diagnostics of the whole parse, in the order of the reference.
    var diagnostics: HCLDiagnostics = []

    init(_ peeker: Peeker) {
      self.peeker = peeker
    }

    /// An object or array that the parser is in.
    private enum Frame {
      /// An object, and the name of the attribute whose value is next, or
      /// `nil` if a name is next.
      case object(open: Token, attributes: [ObjectAttribute], name: (String, HCLRange)?)
      case array(open: Token, values: [Int])
    }

    private mutating func add(_ node: Node) -> Int {
      nodes.append(node)
      return nodes.count - 1
    }

    private mutating func error(_ summary: String, _ detail: String, _ subject: HCLRange) {
      diagnostics.append(
        .error(summary, detail: detail, subject: subject))
    }

    /// Parses one value and gives its index in the nodes. An invalid value
    /// is an ``Node/invalid(range:)`` node at its first token.
    mutating func parseValue() -> Int {
      var stack: [Frame] = []
      while true {
        // Start a value.
        var result: Int
        let token = peeker.peek()
        switch token.type {
        case .openBrace:
          let open = peeker.read()
          if peeker.peek().type == .closeBrace {
            result = closeObject(open, [])
          } else {
            stack.append(.object(open: open, attributes: [], name: nil))
            continue
          }
        case .openBracket:
          let open = peeker.read()
          if peeker.peek().type == .closeBracket {
            result = closeArray(open, [])
          } else {
            stack.append(.array(open: open, values: []))
            continue
          }
        case .number:
          result = add(parseNumber() ?? .invalid(range: token.range))
        case .string:
          result = add(parseString() ?? .invalid(range: token.range))
        case .keyword:
          result = add(parseKeyword() ?? .invalid(range: token.range))
        case .closeBrace:
          error(
            "Missing JSON value",
            "A JSON value must start with a brace, a bracket, a number, a string, or a keyword.",
            token.range)
          result = add(.invalid(range: token.range))
        case .closeBracket:
          error(
            "Missing array element value",
            "A JSON value must start with a brace, a bracket, a number, a string, or a keyword.",
            token.range)
          result = add(.invalid(range: token.range))
        case .endOfFile:
          error("Missing value", "The JSON data ends prematurely.", token.range)
          result = add(.invalid(range: token.range))
        default:
          error(
            "Invalid start of value",
            "A JSON value must start with a brace, a bracket, a number, a string, or a keyword.",
            token.range)
          result = add(.invalid(range: token.range))
        }

        // Give the value to the object or array that it is in, until one
        // needs another value.
        deliver: while true {
          guard let frame = stack.popLast() else { return result }
          switch frame {
          case .object(let open, var attributes, let name):
            if let (name, nameRange) = name {
              attributes.append(ObjectAttribute(name: name, value: result, nameRange: nameRange))
              if let next = objectNext(open, attributes) {
                result = next
                continue deliver
              }
              stack.append(.object(open: open, attributes: attributes, name: nil))
              break deliver
            }
            guard case .string(let name, let nameRange) = nodes[result] else {
              error(
                "Invalid object property name", "A JSON object property name must be a string",
                nodes[result].startRange)
              result = add(.invalid(range: open.range))
              continue deliver
            }
            let colon = peeker.read()
            guard colon.type == .colon else {
              recoverObject(colon)
              if colon.type == .closeBrace || colon.type == .comma {
                // The common mistake of braces in place of brackets.
                error(
                  "Missing object value",
                  "A JSON object attribute must have a value, introduced by a colon.", colon.range)
              } else if colon.type == .equals {
                // Confusion with the native syntax.
                error(
                  "Missing property value colon",
                  "JSON uses a colon as its name/value delimiter, not an equals sign.", colon.range)
              } else {
                error(
                  "Missing property value colon",
                  "A colon must appear between an object property's name and its value.",
                  colon.range)
              }
              result = add(.invalid(range: open.range))
              continue deliver
            }
            stack.append(.object(open: open, attributes: attributes, name: (name, nameRange)))
            break deliver
          case .array(let open, var values):
            values.append(result)
            if let next = arrayNext(open, values) {
              result = next
              continue deliver
            }
            stack.append(.array(open: open, values: values))
            break deliver
          }
        }
      }
    }

    /// Reads what comes after an attribute of an object. Gives the index of
    /// the object or of an invalid node if the object ends, or `nil` if
    /// another attribute follows.
    private mutating func objectNext(_ open: Token, _ attributes: [ObjectAttribute]) -> Int? {
      switch peeker.peek().type {
      case .comma:
        let comma = peeker.read()
        if peeker.peek().type == .closeBrace {
          // A special message for this common mistake.
          error(
            "Trailing comma in object",
            "JSON does not permit a trailing comma after the final property in an object.",
            comma.range)
          return add(.invalid(range: open.range))
        }
        return nil
      case .endOfFile:
        error("Unclosed object", "No closing brace was found for this JSON object.", open.range)
        return add(.invalid(range: open.range))
      case .closeBracket:
        // Read the bracket anyway, so that the peeker is not left at a
        // strange place.
        _ = peeker.read()
        error(
          "Mismatched braces", "A JSON object must be closed with a brace, not a bracket.",
          peeker.peek().range)
        return add(.invalid(range: open.range))
      case .closeBrace:
        return closeObject(open, attributes)
      default:
        recoverObject(peeker.read())
        error(
          "Missing attribute seperator comma",
          "A comma must appear between each property definition in an object.",
          peeker.peek().range)
        return add(.invalid(range: open.range))
      }
    }

    /// Reads what comes after an element of an array. Gives the index of
    /// the array or of an invalid node if the array ends, or `nil` if
    /// another element follows.
    private mutating func arrayNext(_ open: Token, _ values: [Int]) -> Int? {
      switch peeker.peek().type {
      case .comma:
        let comma = peeker.read()
        if peeker.peek().type == .closeBracket {
          // A special message for this common mistake.
          error(
            "Trailing comma in array",
            "JSON does not permit a trailing comma after the final value in an array.",
            comma.range)
          return add(.invalid(range: open.range))
        }
        return nil
      case .colon:
        recoverArray(peeker.read())
        error(
          "Invalid array value", "A colon is not used to introduce values in a JSON array.",
          peeker.peek().range)
        return add(.invalid(range: open.range))
      case .endOfFile:
        recoverArray(peeker.read())
        error("Unclosed object", "No closing bracket was found for this JSON array.", open.range)
        return add(.invalid(range: open.range))
      case .closeBrace:
        recoverArray(peeker.read())
        error(
          "Mismatched brackets", "A JSON array must be closed with a bracket, not a brace.",
          peeker.peek().range)
        return add(.invalid(range: open.range))
      case .closeBracket:
        return closeArray(open, values)
      default:
        recoverArray(peeker.read())
        error(
          "Missing attribute seperator comma",
          "A comma must appear between each value in an array.", peeker.peek().range)
        return add(.invalid(range: open.range))
      }
    }

    private mutating func closeObject(_ open: Token, _ attributes: [ObjectAttribute]) -> Int {
      let close = peeker.read()
      return add(
        .object(
          ObjectValue(
            attributes: attributes, range: open.range.extended(to: close.range),
            openRange: open.range, closeRange: close.range)))
    }

    private mutating func closeArray(_ open: Token, _ values: [Int]) -> Int {
      let close = peeker.read()
      return add(
        .array(
          ArrayValue(
            values: values, range: open.range.extended(to: close.range),
            openRange: open.range)))
    }

    /// Moves the peeker to what seems to be the end of the object after an
    /// error, so that the parse can go on from a reasonable point.
    private mutating func recoverObject(_ token: Token) {
      recover(token, open: .openBrace, close: .closeBrace)
    }

    private mutating func recoverArray(_ token: Token) {
      recover(token, open: .openBracket, close: .closeBracket)
    }

    private mutating func recover(_ token: Token, open: TokenType, close: TokenType) {
      var token = token
      var depth = 1
      while true {
        switch token.type {
        case open:
          depth += 1
        case close:
          depth -= 1
          if depth <= 1 { return }
        case .endOfFile:
          // The source ends before recovery, so the caller deals with it.
          return
        default:
          break
        }
        token = peeker.read()
      }
    }

    private mutating func parseNumber() -> Node? {
      let token = peeker.read()
      // Check the syntax of a JSON number, then parse the number as the
      // native syntax does.
      guard isValidJSONNumber(token.bytes),
        let value = try? CtyValue.number(parsing: String(decoding: token.bytes, as: UTF8.self))
      else {
        error(
          "Invalid JSON number", "There is a syntax error in the given JSON number.", token.range)
        return nil
      }
      return .number(value, range: token.range)
    }

    private mutating func parseString() -> Node? {
      let token = peeker.read()
      switch decodeJSONString(token.bytes) {
      case .string(let value):
        return .string(value, range: token.range)
      case .syntaxError(let offset):
        // The offset counts in columns too, though a column is
        // a grapheme cluster.
        let start = token.range.start.advanced(bytes: offset, columns: offset)
        let end = start.advanced(bytes: 1, columns: 1)
        let errorRange = HCLRange(filename: token.range.filename, start: start, end: end)
        diagnostics.append(
          .error(
            "Invalid JSON string",
            detail: "There is a syntax error in the given JSON string.", subject: errorRange,
            context: errorRange != token.range ? token.range : nil))
        return nil
      }
    }

    private mutating func parseKeyword() -> Node? {
      let token = peeker.read()
      let keyword = String(decoding: token.bytes, as: UTF8.self)
      switch keyword {
      case "true":
        return .boolean(true, range: token.range)
      case "false":
        return .boolean(false, range: token.range)
      case "null":
        return .null(range: token.range)
      case "undefined", "NaN", "Infinity":
        error(
          "Invalid JSON keyword",
          "The JavaScript identifier \(quoteString(keyword)) cannot be used in JSON.", token.range)
        return nil
      default:
        let suggestion = didYouMean(keyword, in: ["false", "true", "null"]) ?? ""
        error(
          "Invalid JSON keyword",
          "\(quoteString(keyword)) is not a valid JSON keyword.\(suggestion)",
          token.range)
        return nil
      }
    }
  }
}
