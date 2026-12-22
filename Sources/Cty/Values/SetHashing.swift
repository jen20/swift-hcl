/// The rules of the set in a set value, which follow the cty equality of
/// values of the element type.
struct SetRules: CtySet.OrderedRules {
  let type: CtyType

  func hash(_ storage: CtyValue.Storage) -> UInt32 {
    CtyValue(type: type, storage: storage).checksum
  }

  /// Whether the cty equality of the two values is true. If either value
  /// is unknown, the result of the equality is unknown, so two unknown
  /// values are not equivalent.
  func equivalent(_ a: CtyValue.Storage, _ b: CtyValue.Storage) -> Bool {
    CtyValue.walkPairs(
      CtyValue(type: type, storage: a), CtyValue(type: type, storage: b), by: SetEquivalence())
      == .equal
  }

  /// Whether the other rules are set rules with an equal type.
  func sameRules(_ other: any CtySet.Rules<CtyValue.Storage>) -> Bool {
    guard let other = other as? SetRules else { return false }
    return type == other.type
  }

  /// The order of the values of a set, where it has one.
  ///
  /// Strings sort in the byte order of their UTF-8, numbers by value, and
  /// false before true. Null values come after the others, and unknown
  /// values after known values. Values of other types sort in an order that
  /// is the same each time, but is not part of the contract.
  func less(_ a: CtyValue.Storage, _ b: CtyValue.Storage) -> Bool {
    let v1 = CtyValue(type: type, storage: a)
    let v2 = CtyValue(type: type, storage: b)

    if v1 == v2 { return false }

    // Null values always sort after non-null values.
    if v2.isNull && !v1.isNull {
      return true
    } else if v1.isNull {
      return false
    }
    // Unknown values always sort after known values.
    if v1.isKnown && !v2.isKnown {
      return true
    } else if !v1.isKnown {
      return false
    }

    switch type {
    case .string:
      return utf8Less(v1.stringValue, v2.stringValue)
    case .bool:
      // false sorts before true.
      return v2.boolValue || !v1.boolValue
    case .number:
      guard case .number(let x, _) = a, case .number(let y, _) = b else { return false }
      return x < y
    default:
      // No other types have an order, so use one that is the same each
      // time.
      return v1.setHashBytes.lexicographicallyPrecedes(v2.setHashBytes)
    }
  }
}

extension CtyValue {
  /// The hash of the value in a set. Equal values have the same checksum in
  /// each run of a program, because it decides the order of some sets. The
  /// marks of the value do not change it.
  package var checksum: UInt32 {
    crc32IEEE(setHashBytes)
  }

  /// The bytes from which a set computes the hash of a value. See
  /// ``setHashBytesAndMarks``.
  var setHashBytes: [UInt8] {
    setHashBytesAndMarks.bytes
  }

  /// The bytes from which a set computes the hash of a value. A set uses the
  /// first ten digits of a number.
  ///
  /// Unknown and null values give bytes that differ from each other and
  /// from all other values of the type, and the separators of compound
  /// values cannot appear in their elements. Values of different types can
  /// give the same bytes.
  ///
  /// Marks are not part of the bytes, because equality ignores them. The
  /// marks of the value and of the values in it come back with the bytes.
  ///
  /// It walks with a stack on the heap, so it works at any depth.
  var setHashBytesAndMarks: (bytes: [UInt8], marks: CtyValueMarks) {
    hashBytes { $0.text(format: "g", precision: 10) }
  }

  /// The bytes of ``setHashBytesAndMarks``, with the given text for each
  /// number.
  func hashBytes(
    number numberText: (BigNumber.Float) -> String
  ) -> (bytes: [UInt8], marks: CtyValueMarks) {
    enum Task {
      case value(CtyValue)
      case text(String)
    }
    var out: [UInt8] = []
    var marks = CtyValueMarks()
    var tasks = [Task.value(self)]
    while let task = tasks.popLast() {
      let value: CtyValue
      switch task {
      case .text(let text):
        out += text.utf8
        continue
      case .value(let next):
        let (unmarked, valueMarks) = next.unmarked()
        marks.formUnion(valueMarks)
        value = unmarked
      }
      if !value.isKnown {
        out += "?".utf8
        continue
      }
      if value.isNull {
        out += "~".utf8
        continue
      }
      switch value.storage {
      case .number(let number, _):
        out += numberText(number).utf8
        continue
      case .bool(let bool):
        out += (bool ? "T" : "F").utf8
        continue
      case .string(let string):
        out += quoteString(string).utf8
        continue
      case .capsule(let box):
        if let hashKey = value.type.capsuleOperations.hashKey {
          out += "«\(quoteString(hashKey(box.value)))»".utf8
        } else {
          // Without a hash function, every value of the type gets the same
          // bytes. That is correct, but large sets get slow.
          out += "«?»".utf8
        }
        continue
      case .null, .unknown, .compound, .marked:
        break
      }
      // The tasks are on a stack, so they are pushed in reverse order.
      let elements = Array(value.elements)
      switch value.type.storage {
      case .map:
        tasks.append(.text("}"))
        for (key, element) in elements.reversed() {
          tasks.append(.text(";"))
          tasks.append(.value(element))
          tasks.append(.text(":"))
          tasks.append(.value(key))
        }
        out += "{".utf8
      case .list, .set:
        tasks.append(.text("]"))
        for (_, element) in elements.reversed() {
          tasks.append(.text(";"))
          tasks.append(.value(element))
        }
        out += "[".utf8
      case .object, .tuple:
        tasks.append(.text(">"))
        for (_, element) in elements.reversed() {
          tasks.append(.text(";"))
          tasks.append(.value(element))
        }
        out += "<".utf8
      default:
        preconditionFailure("unsupported type \(value.type) in set hash")
      }
    }
    return (out, marks)
  }
}

extension CapsuleBox {
  /// Whether two capsule values encapsulate the same object: the same
  /// instance of a class, or the same value without an identity.
  func isIdentical(to other: CapsuleBox) -> Bool {
    if self === other { return true }
    guard Swift.type(of: value) is AnyClass, Swift.type(of: other.value) is AnyClass else {
      return false
    }
    return (value as AnyObject) === (other.value as AnyObject)
  }
}

/// The rules of the equivalence of two values in a set: whether their cty
/// equality is known and true.
///
/// Marked and unknown values are equivalent to no value, and nulls of any
/// types are equivalent.
private struct SetEquivalence: PairwiseEquality {
  var capsules: CapsuleEquality { .full }
  var sets: SetEquality { .byMembership }

  func visit(_ a: CtyValue, _ b: CtyValue) -> PairVisit {
    if a.isMarked || b.isMarked { return .decided(.notEqual) }
    // The equality of an unknown value is unknown, or false.
    if !a.isKnown || !b.isKnown { return .decided(.notEqual) }
    // Nulls are equal regardless of type.
    if a.isNull || b.isNull { return .decided(a.isNull && b.isNull ? .equal : .notEqual) }
    if a.type != b.type { return .decided(.notEqual) }
    return .compare(a, b)
  }

  /// The first pair that is not equal decides the result.
  func combine(_ soFar: PairEquality, _ next: PairEquality) -> PairEquality {
    soFar == .equal ? next : soFar
  }

  func isSettled(_ result: PairEquality) -> Bool {
    result != .equal
  }
}
