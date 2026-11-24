import Cty

extension HCLSyntax {
  /// An expression that indexes a collection with a key that is not a
  /// constant, such as `foo[var.key]`. An index with a constant key is a
  /// step of a traversal instead.
  public final class IndexExpression: Expression, EvaluatingExpression {
    /// The expression of the collection.
    public var collection: any Expression { collectionSlot.value }

    private let collectionSlot: ReleaseSlot<any Expression>

    /// The expression of the key.
    public var key: any Expression { keySlot.value }

    private let keySlot: ReleaseSlot<any Expression>

    /// The range from the start of the collection to the closing bracket.
    public let range: HCLRange

    /// The range of the opening bracket.
    public let openRange: HCLRange

    /// The range of the brackets and the key between them.
    public let bracketRange: HCLRange

    /// Creates an index expression.
    public init(
      collection: any Expression, key: any Expression, range: HCLRange = .unknown,
      openRange: HCLRange = .unknown, bracketRange: HCLRange = .unknown
    ) {
      self.collectionSlot = ReleaseSlot(collection)
      self.keySlot = ReleaseSlot(key)
      self.range = range
      self.openRange = openRange
      self.bracketRange = bracketRange
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(collection, context).then { result in
        let (collection, collectionDiagnostics) = result.pair
        return HCLSyntax.evaluate(self.key, context).map { result in
          let (key, keyDiagnostics) = result.pair
          var (value, indexDiagnostics) = collection.element(at: key, range: self.bracketRange).pair
          setDiagnosticEvalContext(&indexDiagnostics, self, context)
          return HCLResult(
            value, diagnostics: collectionDiagnostics + keyDiagnostics + indexDiagnostics)
        }
      }
    }

    /// The range of the opening bracket.
    public var startRange: HCLRange { openRange }

    /// The child nodes, in order.
    public var children: [any Node] { [collection, key] }
  }
}
