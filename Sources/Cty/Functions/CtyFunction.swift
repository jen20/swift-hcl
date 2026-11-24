/// A function that takes cty values and returns a cty value.
///
/// A function has positional parameters, an optional variadic parameter, a
/// type function that gives the return type for the arguments, and an
/// implementation. A call checks the arguments against the parameters
/// before it calls the implementation. Thus the implementation does not
/// have to handle wrong argument counts, wrong types, null, unknown or
/// marked arguments, unless its parameters allow them.
///
/// ```swift
/// let upper = CtyFunction(
///   parameters: [.init(name: "str", type: .string)],
///   returning: .string,
///   implementation: { args, _ in .string(args[0].stringValue.uppercased()) }
/// )
/// let result = try upper(.string("hello"))
/// ```
///
/// A function is an immutable value, and it is `Sendable`, so a library of
/// functions can be static constants.
public struct CtyFunction: Sendable {
  /// A type function: it gives the return type of the function for the
  /// arguments, or throws if the arguments are not acceptable.
  ///
  /// The arguments can be unknown, even if the parameters do not allow
  /// unknown values. The function can use the known arguments to check
  /// them and to choose the return type. For example, a function that
  /// decodes JSON can return the dynamic type for an unknown string,
  /// and the type of the JSON for a known string.
  ///
  /// The function must throw and not trap. Throw an ``ArgumentError`` to
  /// name the argument that caused the error.
  public typealias TypeFunction = @Sendable (_ arguments: [CtyValue]) throws -> CtyType

  /// An implementation: it gives the result of the function for the
  /// arguments.
  ///
  /// There are always at least as many arguments as positional parameters.
  /// The return type is the result of the type function, so a generic
  /// function need not compute it again. The result must conform to the
  /// return type, or the call throws an ``InvalidResultError``.
  ///
  /// The function must be pure, and it must throw and not trap. Throw an
  /// ``ArgumentError`` to name the argument that caused the error.
  public typealias Implementation =
    @Sendable (_ arguments: [CtyValue], _ returnType: CtyType) throws -> CtyValue

  /// A function that adds refinements to the result of a call.
  public typealias Refiner = @Sendable (inout CtyRefinements) -> Void

  /// A description of the function, or an empty string.
  public var description: String

  /// The positional parameters. They do not include the variadic
  /// parameter.
  public var parameters: [Parameter]

  /// The parameter for the arguments after the positional ones, or `nil`
  /// if the function is not variadic.
  public var variadicParameter: Parameter?

  let returnType: TypeFunction
  let refineResult: Refiner?
  var implementation: Implementation

  /// A function with the parameters, the type function and the
  /// implementation.
  ///
  /// - Parameters:
  ///   - description: A description of the function.
  ///   - parameters: The positional parameters. A call that gives
  ///     arguments that do not conform to them fails.
  ///   - variadicParameter: The parameter for any number of arguments
  ///     after the positional ones, or `nil` for a function that takes
  ///     only the positional arguments. The type function and the
  ///     implementation get these arguments after the positional ones.
  ///   - returnType: The type function. If the return type does not depend
  ///     on the arguments, give the type itself.
  ///   - refineResult: Refinements for every result of the function,
  ///     beyond its type. They must hold for every result. Refine the
  ///     result in the implementation for refinements that hold for only
  ///     some results.
  ///   - implementation: The implementation.
  public init(
    description: String = "",
    parameters: [Parameter] = [],
    variadicParameter: Parameter? = nil,
    returning returnType: @escaping TypeFunction,
    refineResult: Refiner? = nil,
    implementation: @escaping Implementation
  ) {
    self.description = description
    self.parameters = parameters
    self.variadicParameter = variadicParameter
    self.returnType = returnType
    self.refineResult = refineResult
    self.implementation = implementation
  }

  /// A function that returns values of one type for all arguments.
  ///
  /// The other parameters are those of the initializer with a type
  /// function.
  public init(
    description: String = "",
    parameters: [Parameter] = [],
    variadicParameter: Parameter? = nil,
    returning returnType: CtyType,
    refineResult: Refiner? = nil,
    implementation: @escaping Implementation
  ) {
    self.init(
      description: description, parameters: parameters, variadicParameter: variadicParameter,
      returning: { _ in returnType }, refineResult: refineResult, implementation: implementation)
  }

  /// The return type of the function for arguments of the types.
  ///
  /// If some argument values are known, ``returnType(forValues:)`` can
  /// give a more exact type, because the return type of some functions
  /// depends on the values.
  ///
  /// - Throws: An ``ArgumentError`` if an argument does not conform to its
  ///   parameter, a ``CtyError`` for a wrong number of arguments, or the
  ///   error of the type function.
  public func returnType(for argumentTypes: [CtyType]) throws -> CtyType {
    try returnType(forValues: argumentTypes.map { .unknown($0) })
  }

  /// The return type of the function for the arguments. Give an unknown
  /// value of the right type for each argument whose value is not known.
  ///
  /// The type function gets the arguments without the marks that their
  /// parameters do not accept.
  ///
  /// - Throws: An ``ArgumentError`` if an argument is null or does not
  ///   conform to its parameter, a ``CtyError`` for a wrong number of
  ///   arguments, or the error of the type function.
  public func returnType(forValues arguments: [CtyValue]) throws -> CtyType {
    try returnTypeForValues(arguments).type
  }

  /// The return type, and whether an argument of the dynamic type
  /// was given for a parameter that does not allow it.
  private func returnTypeForValues(
    _ arguments: [CtyValue]
  ) throws -> (type: CtyType, dynamicallyTypedArguments: Bool) {
    if variadicParameter != nil {
      guard arguments.count >= parameters.count else {
        throw CtyError(
          "wrong number of arguments (at least \(parameters.count) required; "
            + "\(arguments.count) given)")
      }
    } else {
      guard arguments.count == parameters.count else {
        throw CtyError(
          "wrong number of arguments (\(parameters.count) required; \(arguments.count) given)")
      }
    }

    var arguments = arguments
    for index in arguments.indices {
      let parameter = index < parameters.count ? parameters[index] : variadicParameter!
      let value = arguments[index]

      // The type function gets values with the marks that the
      // implementation gets. A type function that reads values must
      // therefore accept marks to see all of them.
      if !parameter.accepted.contains(.marks) && value.containsMarks {
        arguments[index] = value.unmarked(.recursive).value
      }

      if !parameter.accepted.contains(.null) && value.isNull {
        throw ArgumentError(index: index, message: "argument must not be null")
      }

      // The type function must handle unknown values, but it might not
      // handle the dynamic type.
      if value.type == .dynamic {
        if !parameter.accepted.contains(.dynamicType) {
          return (.dynamic, true)
        }
      } else if let error = value.type.conformanceErrors(to: parameter.type).first {
        // Only the first error counts.
        throw ArgumentError(index: index, error)
      }
    }

    return (try returnType(arguments), false)
  }

  /// Calls the function with the arguments.
  ///
  /// The call checks the arguments against the parameters and gets the
  /// return type, as ``returnType(forValues:)`` does. Then it removes the
  /// marks of each argument whose parameter does not accept marks. If an
  /// argument is unknown and its parameter does not accept unknown values,
  /// or the return type is not known, the result is an unknown value of
  /// the return type. Otherwise the call gives the arguments to the
  /// implementation. The result has the marks that the call removed, and
  /// the refinements of the function.
  ///
  /// - Throws: The errors of ``returnType(forValues:)``, the error of the
  ///   implementation, or an ``InvalidResultError`` if the result of the
  ///   implementation does not conform to the return type.
  public func call(_ arguments: [CtyValue]) throws -> CtyValue {
    let (expectedType, dynamicallyTypedArguments) = try returnTypeForValues(arguments)

    // An argument of the dynamic type gives an unknown result with
    // no refinements. The loop still collects the marks of all the
    // arguments.
    var returnUnknown = dynamicallyTypedArguments
    let refiner = returnUnknown ? nil : refineResult

    var arguments = arguments
    var resultMarks: [CtyValueMarks] = []
    for index in arguments.indices {
      let parameter = index < parameters.count ? parameters[index] : variadicParameter!
      let value = arguments[index]

      let (unmarked, marks) =
        parameter.accepted.contains(.marks)
        ? (value, CtyValueMarks()) : value.unmarked(.recursive)
      if !marks.isEmpty {
        arguments[index] = unmarked
        resultMarks.append(marks)
      }

      if !parameter.accepted.contains(.unknown) && !value.isKnown {
        returnUnknown = true
      }
    }

    var result: CtyValue
    if returnUnknown {
      result = CtyValue.unknown(expectedType).withMarks(resultMarks)
    } else {
      result = try implementation(arguments, expectedType)
      if !resultMarks.isEmpty {
        result = result.withMarks(resultMarks)
      }

      // The result must conform to the return type, so that callers need
      // not handle a function that breaks its own rules.
      if !result.type.conformanceErrors(to: expectedType).isEmpty {
        throw InvalidResultError(result: result, returnType: expectedType)
      }
    }

    // A function refines all of its results, except `CtyValue.dynamic`,
    // which cannot be refined.
    if let refiner, result.isKnown || result.type != .dynamic {
      result = result.refined(refiner)
    }
    return result
  }

  /// Calls the function with the arguments, as ``call(_:)`` does.
  public func callAsFunction(_ arguments: CtyValue...) throws -> CtyValue {
    try call(arguments)
  }

  /// The function with the same parameters and type checks, but whose
  /// calls return an unknown value of the return type.
  ///
  /// Most functions should be pure: they give the same result for the same
  /// arguments. A function that reads a file or the current time is not.
  /// Use this method to put the effect off: call the result during an
  /// earlier check, and the function itself later. The type function must
  /// still be pure, except that it can return ``CtyType/dynamic`` when the
  /// arguments do not yet tell the return type.
  public func returningUnknown() -> CtyFunction {
    var result = self
    result.implementation = { _, returnType in .unknown(returnType) }
    return result
  }
}
