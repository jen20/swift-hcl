import Cty

extension CtyFunction {
  /// Returns the first of the given sequences that has a length greater
  /// than zero.
  public static let coalesceList = CtyFunction(
    description: "Returns the first of the given sequences that has a length greater than zero.",
    variadicParameter: .init(
      name: "vals", description: "List or tuple values to test in the given order.",
      type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
    returning: { args in
      if args.isEmpty {
        throw CtyError("at least one argument is required")
      }
      var argumentTypes: [CtyType] = []
      for arg in args {
        // With an unknown argument, the result can be any of them.
        if !arg.isKnown {
          return .dynamic
        }
        let type = arg.type
        if !type.isListType && !type.isTupleType {
          throw CtyError("coalescelist arguments must be lists or tuples")
        }
        argumentTypes.append(type)
      }
      let first = argumentTypes[0]
      for next in argumentTypes.dropFirst() where next != first {
        return .dynamic
      }
      return first
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      for arg in args {
        if !arg.isKnown {
          // No known, non-empty argument comes before this one, so the
          // result is not known yet.
          return .unknown(returnType)
        }
        if arg.isNull {
          continue
        }
        if arg.elementCount > 0 {
          return arg
        }
      }
      throw CtyError("no non-null arguments")
    }
  )

  /// Removes all empty string elements from the given list of strings.
  public static let compact = CtyFunction(
    description: "Removes all empty string elements from the given list of strings.",
    parameters: [.init(name: "list", type: .list(.string))],
    returning: .list(.string),
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let list = args[0]
      if !list.isWhollyKnown {
        // The result depends on the values of the unknown elements.
        return .unknown(returnType)
      }
      let output = list.arrayValue.filter { !$0.isNull && !$0.stringValue.isEmpty }
      return try .list(of: .string, output)
    }
  )

  /// Removes any duplicate values from the given list, preserving the
  /// order of remaining elements.
  public static let distinct = CtyFunction(
    description:
      "Removes any duplicate values from the given list, preserving the order of remaining elements.",
    parameters: [.init(name: "list", type: .list(.dynamic))],
    returning: { args in args[0].type },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let list = args[0]
      if !list.isWhollyKnown {
        return .unknown(returnType)
      }
      var output: [CtyValue] = []
      for (_, value) in list.elements {
        try appendIfMissing(&output, value)
      }
      return try .list(of: returnType.elementType, output)
    }
  )

  /// Splits a single list into multiple lists where each has at most the
  /// given number of elements.
  public static let chunkList = CtyFunction(
    description:
      "Splits a single list into multiple lists where each has at most the given number of elements.",
    parameters: [
      .init(
        name: "list", description: "The list to split into chunks.",
        type: .list(.dynamic), accepting: .marks),
      .init(
        name: "size",
        description:
          "The maximum length of each chunk. All but the last element of the result is guaranteed to be of exactly this size.",
        type: .number, accepting: .marks),
    ],
    returning: { args in .list(args[0].type) },
    refineResult: refineNonNull,
    implementation: { args, _ in
      // The result gets the marks of the list and of the size. The marks
      // of the elements stay on the elements.
      let (list, listMarks) = args[0].unmarked()
      let (sizeValue, sizeMarks) = args[1].unmarked()
      let marks = listMarks.union(sizeMarks)
      let size: Int
      do {
        size = try sizeValue.readInt()
      } catch {
        throw CtyError("invalid size: \(error)")
      }
      if size < 0 {
        throw CtyError("the size argument must be positive")
      }
      let count = list.elementCount
      // With a size of zero, the whole list is one chunk.
      let chunkSize = size == 0 ? Swift.max(count, 1) : size
      var output: [CtyValue] = []
      var chunk: [CtyValue] = []
      for (i, (_, value)) in list.elements.enumerated() {
        chunk.append(value)
        if (i + 1) % chunkSize == 0 || i + 1 == count {
          output.append(try .list(of: list.type.elementType, chunk))
          chunk = []
        }
      }
      return try CtyValue.list(of: list.type, output).withMarks(marks)
    }
  )

  /// Transforms a list, set, or tuple value into a tuple by replacing any
  /// given elements that are themselves sequences with a flattened tuple
  /// of all of the nested elements concatenated together.
  public static let flatten = CtyFunction(
    description:
      "Transforms a list, set, or tuple value into a tuple by replacing any given elements that are themselves sequences with a flattened tuple of all of the nested elements concatenated together.",
    parameters: [.init(name: "list", type: .dynamic, accepting: .marks)],
    returning: { args in
      if !args[0].isWhollyKnown {
        return .dynamic
      }
      let type = args[0].type
      if !type.isListType && !type.isSetType && !type.isTupleType {
        throw CtyError("can only flatten lists, sets and tuples")
      }
      // The marks are on the values, so the type does not need them.
      let (output, _, known) = flattened(args[0])
      if !known {
        return .dynamic
      }
      return .tuple(output.map(\.type))
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let (list, listMarks) = args[0].unmarked()
      if list.elementCount == 0 {
        return CtyValue.emptyTuple.withMarks(listMarks)
      }
      // The result gets the marks of the nested sequences.
      let (output, marks, known) = flattened(args[0])
      if !known {
        return CtyValue.unknown(returnType).withMarks(marks)
      }
      return CtyValue.tuple(output).withMarks(marks)
    }
  )

  /// Returns the given list with its elements in reverse order.
  public static let reverseList = CtyFunction(
    description: "Returns the given list with its elements in reverse order.",
    parameters: [.init(name: "list", type: .dynamic, accepting: .marks)],
    returning: { args in
      let type = args[0].type
      if type.isTupleType {
        return .tuple(type.tupleElementTypes.reversed())
      }
      // A set is accepted, as a set converts to a list.
      if type.isListType || type.isSetType {
        return .list(type.elementType)
      }
      throw CtyFunction.ArgumentError(
        index: 0, message: "can only reverse list or tuple values, not \(type.friendlyName)")
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let (list, marks) = args[0].unmarked()
      let output = Array(list.arrayValue.reversed())
      if returnType.isTupleType {
        return CtyValue.tuple(output).withMarks(marks)
      }
      return try CtyValue.list(of: returnType.elementType, output).withMarks(marks)
    }
  )

  /// Extracts a subslice of the given list or tuple value.
  public static let slice = CtyFunction(
    description: "Extracts a subslice of the given list or tuple value.",
    parameters: [
      .init(name: "list", type: .dynamic, accepting: .marks),
      .init(name: "start_index", type: .number),
      .init(name: "end_index", type: .number),
    ],
    returning: { args in
      let type = args[0].type
      if type.isSetType {
        throw CtyFunction.ArgumentError(
          index: 0,
          message:
            "cannot slice a set, because its elements do not have indices; explicitly convert to a list if the ordering of the result is not important"
        )
      }
      if !type.isListType && !type.isTupleType {
        throw CtyFunction.ArgumentError(index: 0, message: "must be a list or tuple value")
      }
      let indexes = try sliceIndexes(args)
      if type.isListType {
        return type
      }
      guard let indexes else {
        // Without the indexes, the type of a tuple slice is not known.
        return .dynamic
      }
      return .tuple(Array(type.tupleElementTypes[indexes]))
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let (list, marks) = args[0].unmarked()
      if returnType == .dynamic {
        return CtyValue.dynamic.withMarks(marks)
      }
      // The indexes are known here, or the call would have stopped before.
      guard let indexes = try sliceIndexes(args) else {
        return CtyValue.dynamic.withMarks(marks)
      }
      let output = Array(list.arrayValue[indexes])
      if returnType.isTupleType {
        return CtyValue.tuple(output).withMarks(marks)
      }
      return try CtyValue.list(of: returnType.elementType, output).withMarks(marks)
    }
  )

  /// Appends the value to the list if no element of the list equals it.
  private static func appendIfMissing(_ list: inout [CtyValue], _ element: CtyValue) throws {
    for existing in list where try equal(existing, element).boolValue {
      return
    }
    list.append(element)
  }

  /// The elements of a sequence, with the elements of the nested sequences
  /// in their place, and the marks of the sequences. `known` is false if
  /// the result is not known: an element is unknown or of the dynamic
  /// type, or a sequence has an unknown length.
  private static func flattened(_ value: CtyValue) -> (
    output: [CtyValue], marks: CtyValueMarks, known: Bool
  ) {
    var output: [CtyValue] = []
    var marks = CtyValueMarks()
    var known = true
    // The sequences being flattened, with the index of the next element.
    var stack: [(elements: [CtyValue], next: Int)] = []

    func enter(_ sequence: CtyValue) {
      let (sequence, sequenceMarks) = sequence.unmarked()
      marks = marks.union(sequenceMarks)
      // Without the length of a sequence, the length of the result is not
      // known either.
      guard sequence.length.isKnown else {
        known = false
        return
      }
      stack.append((sequence.arrayValue, 0))
    }

    enter(value)
    while let (elements, next) = stack.last {
      guard next < elements.count else {
        stack.removeLast()
        continue
      }
      stack[stack.count - 1].next += 1
      let element = elements[next]
      // A dynamic value can be a sequence to flatten, so the type is not
      // known.
      if element == .dynamic {
        known = false
      }
      let type = element.type
      guard !element.isNull && (type.isListType || type.isSetType || type.isTupleType) else {
        output.append(element)
        continue
      }
      if !element.isKnown {
        known = false
        marks = marks.union(element.unmarked().marks)
        continue
      }
      enter(element)
    }
    return (output, marks, known)
  }

  /// The range of the slice, or nil if an index is not known.
  private static func sliceIndexes(_ args: [CtyValue]) throws -> Range<Int>? {
    var startIndex = 0
    var endIndex = 0
    var length: Int?
    let list = args[0].unmarked().value
    // A tuple has a length from its type, but a collection can be unknown
    // or have an unknown length.
    if list.type.isTupleType || list.length.isKnown {
      length = list.elementCount
    }
    if args[1].isKnown {
      do {
        startIndex = try args[1].readInt()
      } catch {
        throw CtyFunction.ArgumentError(index: 1, message: "invalid start index: \(error)")
      }
      if startIndex < 0 {
        throw CtyFunction.ArgumentError(index: 1, message: "start index must not be less than zero")
      }
      if let length, startIndex > length {
        throw CtyFunction.ArgumentError(
          index: 1, message: "start index must not be greater than the length of the list")
      }
    }
    if args[2].isKnown {
      do {
        endIndex = try args[2].readInt()
      } catch {
        throw CtyFunction.ArgumentError(index: 2, message: "invalid end index: \(error)")
      }
      if endIndex < 0 {
        throw CtyFunction.ArgumentError(index: 2, message: "end index must not be less than zero")
      }
      if let length, endIndex > length {
        throw CtyFunction.ArgumentError(
          index: 2, message: "end index must not be greater than the length of the list")
      }
    }
    guard args[1].isKnown && args[2].isKnown else {
      return nil
    }
    if startIndex > endIndex {
      throw CtyFunction.ArgumentError(
        index: 1, message: "start index must not be greater than end index")
    }
    return startIndex..<endIndex
  }
}
