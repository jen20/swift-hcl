// The mock types are public, so that a test can inspect and compare them.

import Cty
import HCL

/// A body that works from body content that the caller builds, so a test
/// does not have to parse a real configuration file.
public struct HCLMockBody: HCLBody {
  /// The content of the body.
  public var bodyContent: HCLBodyContent

  /// A mock body with the given content.
  public init(_ content: HCLBodyContent) {
    self.bodyContent = content
  }

  /// The content of the body for the schema. Attributes and blocks that
  /// the schema does not name give errors, as in the native syntax.
  public func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    SchemaMatcher(bodyContent).content(matching: schema)
  }

  /// The content of the body for the schema, and a mock body with the
  /// attributes and blocks that the schema does not name. The diagnostics
  /// are those of the native syntax.
  public func partialContent(matching schema: HCLBodySchema) -> HCLResult<
    HCLPartial<HCLBodyContent>
  > {
    let (partial, diagnostics) = SchemaMatcher(bodyContent).partialContent(matching: schema).pair
    let content = partial.content
    let remain = partial.remainder
    return HCLResult(
      HCLPartial(content: content, remainder: HCLMockBody(remain)), diagnostics: diagnostics)
  }

  /// The attributes of the body. The first block gives an error, as in
  /// the native syntax.
  public func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    SchemaMatcher(bodyContent).attributesOnly()
  }

  /// The missing item range of the content.
  public var missingItemRange: HCLRange { bodyContent.missingItemRange }
}

/// An expression that evaluates to a literal value.
///
/// It can be read as a static list if the value is a known, non-null list
/// or tuple, and as a static map if the value is a known, non-null map or
/// object. Each element becomes a literal expression.
public struct HCLMockLiteralExpression: HCLExpression, Equatable {
  /// The value of the expression.
  public var literal: CtyValue

  /// An expression that evaluates to the value.
  public init(_ literal: CtyValue) {
    self.literal = literal
  }

  /// The literal value, with no diagnostics.
  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    HCLResult(literal)
  }

  /// No variables.
  public var variables: [HCLTraversal] { [] }

  /// A range with the file name `MockExprLiteral`.
  public var range: HCLRange { HCLRange(filename: "MockExprLiteral") }

  /// A range with the file name `MockExprLiteral`.
  public var startRange: HCLRange { range }

  /// A literal expression for each element of a list or tuple value.
  public var staticElements: [any HCLExpression]? {
    let type = literal.type
    guard literal.isKnown, !literal.isNull, type.isListType || type.isTupleType else {
      return nil
    }
    return literal.elements.map { HCLMockLiteralExpression($0.value) }
  }

  /// Literal key and value expressions for each element of a map or
  /// object value, in the order of the keys.
  public var staticPairs: [HCLKeyValuePair]? {
    let type = literal.type
    guard literal.isKnown, !literal.isNull, type.isObjectType || type.isMapType else {
      return nil
    }
    return literal.elements.map {
      HCLKeyValuePair(
        key: HCLMockLiteralExpression($0.key), value: HCLMockLiteralExpression($0.value))
    }
  }
}

/// An expression that evaluates to the value of a variable.
public struct HCLMockVariableExpression: HCLExpression, Equatable {
  /// The variable name.
  public var name: String

  /// An expression that evaluates to the variable with the name.
  public init(_ name: String) {
    self.name = name
  }

  /// The value of the variable in the context or one of its parents. An
  /// undefined variable gives `CtyValue.dynamic` and an error.
  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    var current = context
    while let this = current {
      if let value = this.variables?[name] {
        return HCLResult(value)
      }
      current = this.parent
    }
    return HCLResult(
      .dynamic,
      diagnostics: [
        .error(
          "Reference to undefined variable",
          detail: "Variable \(quoteString(name)) is not defined."
        )
      ])
  }

  /// One traversal: the variable name as a root.
  public var variables: [HCLTraversal] { [traversal] }

  /// A range with the file name `MockExprVariable`.
  public var range: HCLRange { HCLRange(filename: "MockExprVariable") }

  /// A range with the file name `MockExprVariable`.
  public var startRange: HCLRange { range }

  /// The variable name as a root traversal.
  public var staticTraversal: HCLTraversal? { traversal }

  private var traversal: HCLTraversal { HCLTraversal(name, range: range) }
}

/// An expression that evaluates an absolute traversal.
public struct HCLMockTraversalExpression: HCLExpression, Equatable {
  /// The traversal.
  public var traversal: HCLTraversal

  /// An expression that evaluates the absolute traversal.
  public init(_ traversal: HCLTraversal) {
    self.traversal = traversal
  }

  /// An expression that evaluates the absolute traversal in the native
  /// syntax source, parsed with the file name `MockExprTraversal`.
  ///
  /// - Precondition: The source is a valid absolute traversal.
  public init(source: String) {
    let (traversal, diagnostics) = HCLSyntax.parseAbsoluteTraversal(
      Array(source.utf8), filename: "MockExprTraversal", start: .initial
    ).pair
    guard let traversal, !diagnostics.hasErrors else {
      preconditionFailure("the source is not a traversal: \(diagnostics)")
    }
    self.traversal = traversal
  }

  /// The result of the traversal in the context.
  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    traversal.evaluate(in: context)
  }

  /// One traversal: the traversal of the expression.
  public var variables: [HCLTraversal] { [traversal] }

  /// The source range of the traversal.
  public var range: HCLRange { traversal.sourceRange }

  /// The source range of the traversal.
  public var startRange: HCLRange { range }

  /// The traversal.
  public var staticTraversal: HCLTraversal? { traversal }
}

/// An expression that evaluates to a list of the values of its element
/// expressions. It can be read as a static list.
public struct HCLMockListExpression: HCLExpression {
  /// The element expressions.
  public var expressions: [any HCLExpression]

  /// An expression that evaluates to a list of the values of the
  /// expressions.
  public init(_ expressions: [any HCLExpression]) {
    self.expressions = expressions
  }

  /// A list of the values of the element expressions, with their
  /// diagnostics. With no elements, an empty list of the dynamic
  /// type. If the element values have different types, an unknown
  /// value of the dynamic type with an error diagnostic.
  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    if expressions.isEmpty {
      return HCLResult(.emptyList(of: .dynamic))
    }
    var values: [CtyValue] = []
    values.reserveCapacity(expressions.count)
    var diagnostics = HCLDiagnostics()
    for expression in expressions {
      let (value, valueDiagnostics) = expression.evaluate(in: context).pair
      diagnostics.append(contentsOf: valueDiagnostics)
      values.append(value)
    }
    do {
      return HCLResult(try .list(values), diagnostics: diagnostics)
    } catch {
      diagnostics.append(
        .error(
          "Invalid list elements", detail: error.description,
          subject: range))
      return HCLResult(.dynamic, diagnostics: diagnostics)
    }
  }

  /// The variables of the element expressions, in order.
  public var variables: [HCLTraversal] { expressions.flatMap(\.variables) }

  /// A range with the file name `MockExprList`.
  public var range: HCLRange { HCLRange(filename: "MockExprList") }

  /// A range with the file name `MockExprList`.
  public var startRange: HCLRange { range }

  /// The element expressions.
  public var staticElements: [any HCLExpression]? { expressions }
}

extension [String: HCLAttribute] {
  /// Attributes from expressions by name. Each attribute has the name of its
  /// key, and ranges with the file name `MockAttrs`.
  public init(mocking expressions: [String: any HCLExpression]) {
    self = expressions.reduce(into: [:]) { result, entry in
      result[entry.key] = HCLAttribute(
        name: entry.key,
        expression: entry.value,
        range: HCLRange(filename: "MockAttrs"),
        nameRange: HCLRange(filename: "MockAttrs"))
    }
  }
}
