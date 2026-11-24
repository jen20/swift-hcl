import Cty
import HCL

/// A convention to describe types in configuration files, with type
/// expressions.
///
/// A type expression is read statically from an `HCLExpression`, so it
/// cannot use the usual operators of the language. This is like the type
/// expressions of a language with static types:
///
/// ```hcl
/// variable "example" {
///   type = list(string)
/// }
/// ```
public enum HCLTypeExpression {
  /// A type constraint and the default values of its optional attributes.
  public struct Constraint: Sendable, Equatable {
    /// The type.
    public var type: CtyType

    /// The default values, or `nil` if the type has none.
    public var defaults: Defaults?

    /// Creates a constraint.
    public init(type: CtyType, defaults: Defaults? = nil) {
      self.type = type
      self.defaults = defaults
    }
  }

  /// The type that the expression describes, or error diagnostics if it is
  /// not a type expression.
  public static func type(_ expression: any HCLExpression) -> HCLResult<CtyType> {
    getType(expression, constraint: false, withDefaults: false).map(\.type)
  }

  /// The type constraint that the expression describes, or error
  /// diagnostics if it is not a type constraint expression.
  ///
  /// A type constraint has the same structure as a type, and it also
  /// accepts the keyword `any` for `CtyType.dynamic`, which is
  /// often a wildcard in type checks and type conversions. The attributes
  /// of an object type can be optional, as `optional(type)`.
  public static func typeConstraint(_ expression: any HCLExpression) -> HCLResult<CtyType> {
    getType(expression, constraint: true, withDefaults: false).map(\.type)
  }

  /// The type constraint that the expression describes, as
  /// ``typeConstraint(_:)`` reads it, and the default values of its
  /// optional object attributes, given as `optional(type, default)`.
  public static func typeConstraintAndDefaults(_ expression: any HCLExpression)
    -> HCLResult<Constraint>
  {
    getType(expression, constraint: true, withDefaults: true)
  }

  /// The type as a type expression in the native syntax.
  ///
  /// It is for an application that uses type expressions, whose users know
  /// their syntax. For other applications, the less exact
  /// `CtyType.friendlyName` can be clearer.
  ///
  /// The result is useful only for the types that ``type(_:)`` and
  /// ``typeConstraint(_:)`` give. An attribute name that is not a valid
  /// identifier is in quotes, and a capsule type gives its name. The
  /// functions do not accept these.
  public static func typeString(_ type: CtyType) -> String {
    type.expressionText(separator: ",", assignment: "=", marksOptionalAttributes: false)
  }
}
