import Cty

extension CtyFunction {
  /// Calculates the cartesian product of two or more sets.
  ///
  /// If all the arguments are lists or tuples, the result is a list of
  /// tuples in the order of the arguments. Otherwise it is a set of tuples.
  ///
  /// A product too large to allocate throws a `CtyError`, also if its size
  /// overflows `Int`.
  public static let setProduct = CtyFunction(
    description: "Calculates the cartesian product of two or more sets.",
    variadicParameter: .init(
      name: "sets",
      description:
        "The sets to consider. Also accepts lists and tuples, and if all arguments are of list or tuple type then the result will preserve the input ordering",
      type: .dynamic, accepting: [.unknown, .marks]),
    returning: { args in
      if args.count < 2 {
        throw CtyError("at least two arguments are required")
      }
      var listCount = 0
      var elementTypes: [CtyType] = []
      for (i, arg) in args.enumerated() {
        let type = arg.type
        if type.isSetType {
          elementTypes.append(type.elementType)
        } else if type.isListType {
          elementTypes.append(type.elementType)
          listCount += 1
        } else if type.isTupleType {
          // A tuple is accepted if its elements convert to one type.
          let tupleTypes = type.tupleElementTypes
          if tupleTypes.isEmpty {
            elementTypes.append(.dynamic)
            listCount += 1
            continue
          }
          guard let (elementType, _) = CtyType.unified(tupleTypes, allowing: .valueDependent) else {
            throw CtyFunction.ArgumentError(
              index: i, message: "all elements must be of the same type")
          }
          elementTypes.append(elementType)
          listCount += 1
        } else {
          throw CtyFunction.ArgumentError(index: i, message: "a set or a list is required")
        }
      }
      if listCount == args.count {
        return .list(.tuple(elementTypes))
      }
      return .set(.tuple(elementTypes))
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let elementType = returnType.elementType
      var total = 1
      var hasUnknownLength = false
      var values: [[CtyValue]] = []
      // The result gets the marks of all the arguments, so the loop goes
      // on after an argument of unknown length.
      var marks = CtyValueMarks()
      let args = args.map { arg in
        let (value, argMarks) = arg.unmarked()
        marks = marks.union(argMarks)
        return value
      }
      for value in args {
        if !(value.isKnown && value.length.isKnown) {
          hasUnknownLength = true
          continue
        }
        // The type function has checked that the arguments are sequences.
        // An overflow sets the total to -1, and the check below throws.
        let (product, overflow) = total.multipliedReportingOverflow(by: value.elementCount)
        total = overflow ? -1 : product
        values.append(value.arrayValue)
      }

      if hasUnknownLength {
        return productOfUnknownLength(args, returnType).withMarks(marks)
      }
      // The result holds `total` tuples. This check throws
      // for a result that is too large before any allocation, and for every
      // overflow.
      if total < 0 || total > maxAllocation / 24 || total > maxAllocation / 32 / args.count {
        throw CtyError("the product has too many elements")
      }

      let tupleTypes = elementType.tupleElementTypes
      var product: [CtyValue] = []
      product.reserveCapacity(total)
      var indexes = Array(repeating: 0, count: args.count)
      for _ in 0..<total {
        var tuple: [CtyValue] = []
        tuple.reserveCapacity(args.count)
        for (j, n) in indexes.enumerated() {
          var value = values[j][n]
          let type = tupleTypes[j]
          if value.type != type {
            do {
              value = try value.converted(to: type)
            } catch {
              // The type function has checked this already.
              throw CtyError(
                "failed to convert argVals[\(j)][\(n)] to \(type.friendlyName); this is a bug in cty"
              )
            }
          }
          tuple.append(value)
        }
        product.append(.tuple(tuple))

        for j in indexes.indices.reversed() {
          indexes[j] += 1
          if indexes[j] < values[j].count {
            break
          }
          indexes[j] = 0
        }
      }
      if returnType.isListType {
        return try CtyValue.list(of: elementType, product).withMarks(marks)
      }
      return try CtyValue.set(of: elementType, product).withMarks(marks)
    }
  )

  /// Returns the unknown product of sequences of which at least one has an
  /// unknown length, refined with the bounds of its length.
  private static func productOfUnknownLength(_ args: [CtyValue], _ returnType: CtyType)
    -> CtyValue
  {
    let result = CtyValue.unknown(returnType)
    var maxLength = 1
    var isNeverEmpty = true
    for arg in args {
      let range = arg.range
      let type = range.type
      let argMaxLength: Int
      if type.isCollectionType {
        guard let maximumLength = range.maximumLength else { return result }
        argMaxLength = maximumLength
        if range.minimumLength == 0 { isNeverEmpty = false }
      } else if type.isTupleType {
        argMaxLength = type.length
      } else {
        // This cannot happen, but an unrefined result is correct.
        return result
      }
      // Bounds over these limits give an unrefined result, which keeps the
      // product from overflowing.
      if argMaxLength > 1024 {
        return result
      }
      maxLength *= argMaxLength
      if maxLength > 2048 {
        return result
      }
    }
    if maxLength == 0 {
      // This usually makes the result a known empty collection.
      return result.refined { $0.limitLength(to: 0) }
    }
    // The product is empty if any input is. If no input can be empty,
    // merges of set elements cannot leave fewer than one element.
    return result.refined {
      if isNeverEmpty { $0.limitLength(to: 1...) }
      $0.limitLength(to: ...maxLength)
    }
  }
}

/// The largest size in bytes of the result of `setproduct`. A product above
/// it fails before any allocation. If `Int` has 32 bits, it is `Int.max`.
private let maxAllocation = Int(clamping: Int64(1) << 48)
