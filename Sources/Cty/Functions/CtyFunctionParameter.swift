extension CtyFunction {
  /// A parameter of a function: the rules for the arguments that a call
  /// gives in its place.
  public struct Parameter: Sendable {
    /// The name of the parameter. The function does not use it, but
    /// callers can use it in documentation and in error messages.
    public var name: String

    /// A description of the parameter, or an empty string.
    public var description: String

    /// The type that each argument for the parameter must conform to.
    /// ``CtyType/dynamic``, at the top level or inside a compound type,
    /// accepts any type, so a function can be generic.
    public var type: CtyType

    /// The special arguments that the function handles itself.
    public var accepted: SpecialArguments

    /// A parameter of the type.
    ///
    /// - Parameters:
    ///   - name: The name, for documentation and error messages.
    ///   - description: A description of the parameter.
    ///   - type: The type that each argument must conform to.
    ///   - accepted: The special arguments that the function handles itself.
    ///     A call handles the others, as ``SpecialArguments`` says.
    public init(
      name: String = "",
      description: String = "",
      type: CtyType,
      accepting accepted: SpecialArguments = []
    ) {
      self.name = name
      self.description = description
      self.type = type
      self.accepted = accepted
    }
  }

  /// The arguments that a call handles in place of the function, unless the
  /// parameter accepts them.
  public struct SpecialArguments: OptionSet, Sendable {
    /// The bits of the set.
    public let rawValue: Int

    /// A set with the bits.
    public init(rawValue: Int) {
      self.rawValue = rawValue
    }

    /// Null arguments.
    ///
    /// If the parameter does not accept them, a call with a null argument
    /// throws.
    public static let null = SpecialArguments(rawValue: 1 << 0)

    /// Unknown arguments.
    ///
    /// If the parameter does not accept them, a call with an unknown
    /// argument returns an unknown value of the return type, and does not
    /// call the implementation. The type function always gets unknown
    /// arguments.
    public static let unknown = SpecialArguments(rawValue: 1 << 1)

    /// Arguments of type ``CtyType/dynamic``.
    ///
    /// If the parameter does not accept them, the return type for such an
    /// argument is ``CtyType/dynamic``, and a call returns
    /// ``CtyValue/dynamic`` without calling the type function or the
    /// implementation.
    ///
    /// ``CtyValue/dynamic`` is also unknown, so the implementation gets it
    /// only if the parameter also accepts ``unknown``. With this option
    /// alone, the type function gets the dynamic value, and a call returns
    /// an unknown value of the type that the type function returns. A
    /// function with a fixed return type should use this option, so that its
    /// result has a type even when its arguments do not.
    public static let dynamicType = SpecialArguments(rawValue: 1 << 2)

    /// Arguments with marks, at any depth.
    ///
    /// If the parameter does not accept them, the call removes the marks of
    /// the argument before it calls the type function and the
    /// implementation, and puts them on the result. If it does, the function
    /// must put the marks on its result itself. An unknown result that the
    /// call returns without calling the implementation does not get the marks
    /// of such an argument.
    public static let marks = SpecialArguments(rawValue: 1 << 3)
  }
}
