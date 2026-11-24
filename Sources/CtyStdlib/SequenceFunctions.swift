import Cty

extension CtyFunction {
  /// Concatenates together all of the given lists or tuples into a single
  /// sequence, preserving the input order.
  ///
  /// If all of the given sequences are lists whose element types unify,
  /// the result is a list. Otherwise, it is a tuple.
  public static let concat = CtyFunction(
    description:
      "Concatenates together all of the given lists or tuples into a single sequence, preserving the input order.",
    variadicParameter: .init(name: "seqs", type: .dynamic, accepting: .marks),
    returning: { args in
      if args.isEmpty {
        throw CtyError("at least one argument is required")
      }

      if args[0].type.isListType && args.allSatisfy(\.type.isListType) {
        // The result is a list if all the arguments are lists with a
        // common element type.
        if let (commonType, _) = CtyType.unified(args.map(\.type), allowing: .valueDependent) {
          return commonType
        }
      }

      var elementTypes: [CtyType] = []
      for (index, value) in args.enumerated() {
        // Only the types and the lengths count, so the marks can go.
        let value = value.unmarked(.recursive).value
        let type = value.type
        if type.isTupleType {
          elementTypes += type.tupleElementTypes
        } else if type.isListType {
          if !value.isKnown {
            // The tuple type needs the number of elements of the list.
            return .dynamic
          }
          elementTypes += Array(repeating: type.elementType, count: value.elementCount)
        } else {
          throw CtyFunction.ArgumentError(
            index: index, message: "all arguments must be lists or tuples; got \(type.friendlyName)"
          )
        }
      }
      return .tuple(elementTypes)
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      // The result gets the marks of the sequences. The marks of their
      // elements stay on the elements.
      var values: [CtyValue] = []
      var marks = CtyValueMarks()
      if returnType.isListType {
        // All the arguments are lists of the return type, or of a type
        // that converts to it.
        for (index, arg) in args.enumerated() {
          let list: CtyValue
          do {
            list = try arg.converted(to: returnType)
          } catch {
            // The conversion can fail, because the type function unifies
            // unsafely.
            throw CtyFunction.ArgumentError(index: index, error)
          }
          let (unmarked, listMarks) = list.unmarked()
          marks = marks.union(listMarks)
          values += unmarked.elements.map(\.value)
        }
        return try CtyValue.list(of: returnType.elementType, values).withMarks(marks)
      }

      // The return type is a tuple type, so the arguments are lists and
      // tuples, all known, whose elements make a tuple of that type.
      for sequence in args {
        let (unmarked, sequenceMarks) = sequence.unmarked()
        marks = marks.union(sequenceMarks)
        values += unmarked.elements.map(\.value)
      }
      return CtyValue.tuple(values).withMarks(marks)
    }
  )

  /// Returns a list of numbers spread evenly over a particular range.
  ///
  /// With three arguments, they are the start, the end and the step. With
  /// two, they are the start and the end, and the step is 1 or -1. With
  /// one, it is the end, the start is 0 and the step is 1 or -1. The list
  /// starts with the start and adds the step until it reaches the end,
  /// which it does not include.
  ///
  /// The list is limited to 1024 values. The call fails for a step that is
  /// `CtyValue.zero` itself, or a copy of it. Another zero step, such as
  /// `.number(0)`, makes values until the limit.
  public static let range = CtyFunction(
    description: "Returns a list of numbers spread evenly over a particular range.",
    variadicParameter: .init(name: "params", type: .number),
    returning: .list(.number),
    refineResult: refineNonNull,
    implementation: { args, _ in
      let start: CtyValue
      let end: CtyValue
      let step: CtyValue
      switch args.count {
      case 1:
        start = .zero
        end = args[0]
        step = .number(args[0].isLess(than: .zero).boolValue ? -1 : 1)
      case 2:
        start = args[0]
        end = args[1]
        step = .number(args[1].isLess(than: args[0]).boolValue ? -1 : 1)
      case 3:
        (start, end, step) = (args[0], args[1], args[2])
      default:
        throw CtyError("must have one, two, or three arguments")
      }

      if step.isIdentical(to: .zero) {
        throw CtyFunction.ArgumentError(index: 2, message: "step must not be zero")
      }
      let down = step.isLess(than: .zero).boolValue
      if down {
        if end.isGreater(than: start).boolValue {
          throw CtyFunction.ArgumentError(
            index: 1, message: "end must be less than start when step is negative")
        }
      } else if end.isLess(than: start).boolValue {
        throw CtyFunction.ArgumentError(
          index: 1, message: "end must be greater than start when step is positive")
      }

      var values: [CtyValue] = []
      var number = start
      while !(down ? number.isLessThanOrEqual(to: end) : number.isGreaterThanOrEqual(to: end))
        .boolValue
      {
        if values.count >= 1024 {
          // An artificial limit, to stop bad arguments from using huge
          // amounts of memory.
          throw CtyError(
            "more than 1024 values were generated; either decrease the difference between start and end or use a smaller step"
          )
        }
        values.append(number)
        number = try number.adding(step)
      }

      return try .list(of: .number, values)
    }
  )
}
