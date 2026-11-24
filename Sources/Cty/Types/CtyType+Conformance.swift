extension CtyType {
  /// The ways in which the type does not conform to the given type, or an
  /// empty array if it conforms.
  ///
  /// Conformance is type equality with one exception: the dynamic
  /// type in `other`, at any depth, allows any type. An application
  /// can add its own conversions on top to make a looser rule.
  ///
  /// The messages are for the users of the application, in the terms of
  /// cty. The path of each error says where in the type the problem is.
  /// An index step into a collection has an unknown key, which stands for
  /// any element. The order of the errors about the attributes of one
  /// object follows the attribute names.
  public func conformanceErrors(to other: CtyType) -> [CtyPathError] {
    var errors: [CtyPathError] = []
    // The stack holds the pairs still to test, last first,
    // with the step to each pair and the length of its path. The path of
    // the pair under test changes in place.
    var path = CtyPath()
    var pairs: [(depth: Int, step: CtyPathStep?, given: CtyType, want: CtyType)] = [
      (0, nil, self, other)
    ]
    func error(_ message: String) {
      errors.append(CtyPathError(path: path, message: message))
    }
    while let (depth, step, given, want) = pairs.popLast() {
      if let step {
        path.truncate(to: depth - 1)
        path.append(step)
      }
      let childDepth = depth + 1
      if want == .dynamic || given == want {
        // Anything goes, and equal types always conform.
        continue
      }

      // The rest finds out what does not conform, so that the message can
      // say it, and not only give the names of the two types.
      switch (given.storage, want.storage) {
      case (.object(let givenNode), .object(let wantNode)):
        for name in givenNode.attributeNames where wantNode.attributeIndex[name] == nil {
          error("unsupported attribute \(quoteString(name))")
        }
        for name in wantNode.attributeNames where givenNode.attributeIndex[name] == nil {
          error("missing required attribute \(quoteString(name))")
        }
        for (name, wantType) in zip(wantNode.attributeNames, wantNode.types).reversed() {
          if let index = givenNode.attributeIndex[name] {
            pairs.append((childDepth, .attribute(name), givenNode.types[index], wantType))
          }
        }
      case (.tuple(let givenNode), .tuple(let wantNode)):
        if givenNode.types.count != wantNode.types.count {
          error("\(wantNode.types.count) elements are required, but got \(givenNode.types.count)")
          continue
        }
        for (index, (givenType, wantType)) in zip(givenNode.types, wantNode.types).enumerated()
          .reversed()
        {
          pairs.append((childDepth, .index(.number(index)), givenType, wantType))
        }
      case (.list(let givenNode), .list(let wantNode)):
        pairs.append((childDepth, .index(.unknown(.number)), givenNode.types[0], wantNode.types[0]))
      case (.map(let givenNode), .map(let wantNode)):
        pairs.append((childDepth, .index(.unknown(.string)), givenNode.types[0], wantNode.types[0]))
      case (.set(let givenNode), .set(let wantNode)):
        let key = CtyValue.unknown(givenNode.types[0])
        pairs.append((childDepth, .index(key), givenNode.types[0], wantNode.types[0]))
      default:
        error("\(want.friendlyName) required, but received \(given.friendlyName)")
      }
    }
    return errors
  }
}
