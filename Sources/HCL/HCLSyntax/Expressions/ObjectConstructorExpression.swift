import Cty

extension HCLSyntax {
  /// An expression that makes an object from its items: `{a = 1, b = 2}`.
  public final class ObjectConstructorExpression: Expression, EvaluatingExpression {
    /// The items, in source order.
    public var items: [ObjectConstructorItem] { itemsSlot.value }

    private let itemsSlot: ReleaseSlot<[ObjectConstructorItem]>

    /// The range from the opening brace to the closing brace.
    public let range: HCLRange

    /// The range of the opening brace.
    public let openRange: HCLRange

    /// Creates an object constructor expression.
    public init(
      items: [ObjectConstructorItem], range: HCLRange = .unknown, openRange: HCLRange = .unknown
    ) {
      self.itemsSlot = ReleaseSlot(items)
      self.range = range
      self.openRange = openRange
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      .later {
        var attributes: [String: CtyValue] = [:]
        var diagnostics = HCLDiagnostics()
        var marks = CtyValueMarks()
        // Any key that is unknown or has errors makes the set of attributes
        // unknown. All of the items still evaluate, for their diagnostics.
        var known = true

        return Trampoline.forEach(self.items) { item in
          return HCLSyntax.evaluate(item.keyExpression, context).then { result in
            let (key, keyDiagnostics) = result.pair
            return HCLSyntax.evaluate(item.valueExpression, context).map { result in
              let (value, valueDiagnostics) = result.pair
              diagnostics.append(contentsOf: keyDiagnostics)
              diagnostics.append(contentsOf: valueDiagnostics)

              if keyDiagnostics.hasErrors {
                known = false
                return
              }

              if key.isNull {
                diagnostics.append(
                  .error(
                    "Null value as key",
                    detail: "Can't use a null value as a key.",
                    subject: item.valueExpression.range, expression: item.keyExpression,
                    evaluationContext: context))
                known = false
                return
              }

              let (unmarkedKey, keyMarks) = key.unmarked()
              marks.formUnion(keyMarks)

              let stringKey: CtyValue
              do {
                stringKey = try unmarkedKey.converted(to: .string)
              } catch {
                diagnostics.append(
                  .error(
                    "Incorrect key type",
                    detail: "Can't use this value as a key: \(error).",
                    subject: item.keyExpression.range, expression: item.keyExpression,
                    evaluationContext: context))
                known = false
                return
              }

              if !stringKey.isKnown {
                known = false
                return
              }

              attributes[stringKey.stringValue] = value
            }
          }
        }.map { _ in
          if !known {
            return HCLResult(.dynamic, diagnostics: diagnostics)
          }
          return HCLResult(CtyValue.object(attributes).withMarks(marks), diagnostics: diagnostics)
        }
      }
    }

    /// The range of the opening brace.
    public var startRange: HCLRange { openRange }

    /// The child nodes, in order.
    public var children: [any Node] { items.flatMap { [$0.keyExpression, $0.valueExpression] } }
  }

  /// An item of an object constructor: a key and a value.
  public struct ObjectConstructorItem: Sendable {
    /// The key. The parser wraps each key in an
    /// ``ObjectConstructorKeyExpression``.
    public var keyExpression: any Expression

    /// The value.
    public var valueExpression: any Expression

    /// An item from its key and its value.
    public init(keyExpression: any Expression, valueExpression: any Expression) {
      self.keyExpression = keyExpression
      self.valueExpression = valueExpression
    }
  }

  /// The key of an item of an object constructor. A bare name as a key,
  /// such as `name` in `{name = 1}`, is the string `"name"`, not a
  /// reference to a variable.
  public final class ObjectConstructorKeyExpression: Expression, EvaluatingExpression {
    /// The expression of the key.
    public var wrapped: any Expression { wrappedSlot.value }

    private let wrappedSlot: ReleaseSlot<any Expression>

    /// Whether the key was in parentheses, which makes a bare name a
    /// reference to a variable.
    public let isParenthesized: Bool

    /// A key from its expression and whether it was in parentheses.
    public init(wrapped: any Expression, isParenthesized: Bool = false) {
      self.wrappedSlot = ReleaseSlot(wrapped)
      self.isParenthesized = isParenthesized
    }

    /// The name of the key if it is a bare name, or `nil`.
    var literalName: String? {
      wrapped.staticKeyword
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      .later {
        if !self.isParenthesized {
          // A bare traversal with dots could be a reference or a name with
          // dots in it. To avoid confusing errors later, it is an error.
          // The check is here, not in the parser, so that an application
          // can accept such keys in a static analysis.
          if let traversal = self.wrapped as? ScopeTraversalExpression,
            !traversal.traversal.path.isEmpty
          {
            return .value(
              HCLResult(
                .dynamic,
                diagnostics: [
                  .error(
                    "Ambiguous attribute key",
                    detail:
                      "If this expression is intended to be a reference, wrap it in parentheses. If it's instead intended as a literal name containing periods, wrap it in quotes to create a string literal.",
                    subject: self.range)
                ]))
          }

          if let name = self.literalName {
            return .value(HCLResult(.string(name)))
          }
        }
        return HCLSyntax.evaluate(self.wrapped, context)
      }
    }

    /// The range of the expression of the key.
    public var range: HCLRange { wrapped.range }

    /// The start range of the expression of the key.
    public var startRange: HCLRange { HCLSyntax.startRange(of: wrapped) }

    /// The child nodes, in order.
    public var children: [any Node] {
      // A bare name is not an expression of its own.
      literalName == nil ? [wrapped] : []
    }
  }
}

extension HCLSyntax.ObjectConstructorExpression {
  /// The key and value expressions of the items, in source order.
  public var staticPairs: [HCLKeyValuePair]? {
    items.map { HCLKeyValuePair(key: $0.keyExpression, value: $0.valueExpression) }
  }
}

extension HCLSyntax.ObjectConstructorKeyExpression {
  /// The traversal of the wrapped expression, or `nil` if the key is in
  /// parentheses.
  public var staticTraversal: HCLTraversal? {
    if isParenthesized {
      return nil
    }
    return wrapped.staticTraversal
  }
}
