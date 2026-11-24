import Cty

extension HCLSyntax {
  /// A splat expression, which applies an expression to each element of a
  /// sequence: `foo[*].bar`, or the older attribute-only form `foo.*.bar`.
  ///
  /// A value that is not a sequence works as a tuple of that one value, or
  /// as an empty tuple if it is null.
  public final class SplatExpression: Expression, EvaluatingExpression {
    /// The expression of the sequence.
    public var source: any Expression { sourceSlot.value }

    private let sourceSlot: ReleaseSlot<any Expression>

    /// The expression for each element. It uses ``item`` for the element.
    public var each: any Expression { eachSlot.value }

    private let eachSlot: ReleaseSlot<any Expression>

    /// The placeholder for the element in ``each``.
    public let item: AnonymousSymbolExpression

    /// Whether the expression uses the older attribute-only syntax `.*`
    /// from HIL, not `[*]`. The parser then only allows attribute steps
    /// after the marker.
    public let isAttributeOnly: Bool

    /// The range from the start of the source to the end of the expression for
    /// each element.
    public let range: HCLRange

    /// The range of the marker, `[*]` or `.*`.
    public let markerRange: HCLRange

    /// Creates a splat expression.
    public init(
      source: any Expression, each: any Expression, item: AnonymousSymbolExpression,
      isAttributeOnly: Bool = false, range: HCLRange = .unknown,
      markerRange: HCLRange = .unknown
    ) {
      self.sourceSlot = ReleaseSlot(source)
      self.eachSlot = ReleaseSlot(each)
      self.item = item
      self.isAttributeOnly = isAttributeOnly
      self.range = range
      self.markerRange = markerRange
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(source, context).then { result in
        var (sourceValue, diagnostics) = result.pair
        if diagnostics.hasErrors {
          // Evaluate the item here for any more diagnostics. With no
          // value set, the item is the dynamic unknown value.
          diagnostics.append(contentsOf: self.item.evaluate(in: context).diagnostics)
          return .value(HCLResult(.dynamic, diagnostics: diagnostics))
        }

        var sourceType = sourceValue.type

        // A value that is not a sequence works as a tuple of one element,
        // or as an empty tuple if it is null.
        let autoUpgrade =
          !(sourceType.isTupleType || sourceType.isListType || sourceType.isSetType)

        if sourceValue.isNull {
          if autoUpgrade {
            return .value(
              HCLResult(
                CtyValue.emptyTuple.withSameMarks(as: sourceValue), diagnostics: diagnostics))
          }
          diagnostics.append(
            .error(
              "Splat of null value",
              detail:
                "Splat expressions (with the * symbol) cannot be applied to null sequences.",
              subject: self.source.range,
              context: self.source.range.extended(to: self.markerRange),
              expression: self.source, evaluationContext: context))
          return .value(HCLResult(.dynamic, diagnostics: diagnostics))
        }

        if sourceType == .dynamic {
          // With no type for the source, the result type is not known
          // either.
          return .value(
            HCLResult(CtyValue.dynamic.withSameMarks(as: sourceValue), diagnostics: diagnostics))
        }

        var upgradedUnknown = false
        if autoUpgrade {
          // An unknown value that can be null upgrades to a tuple whose
          // length is not known. The steps after the marker still run, to
          // check them, for example that an attribute exists.
          if !sourceValue.isKnown && sourceValue.unmarked().value.range.canBeNull {
            upgradedUnknown = true
          }
          sourceValue = CtyValue.tuple([sourceValue]).withSameMarks(as: sourceValue)
          sourceType = sourceValue.type
        }

        if !sourceValue.isKnown {
          // The result is unknown, but of a known type, so that type checks
          // downstream can go on.
          return self.resultType(sourceType, context).map { result in
            let (type, typeDiagnostics) = result.pair
            diagnostics.append(contentsOf: typeDiagnostics)
            var result = CtyValue.unknown(type)
            if type != .dynamic {
              result = result.refinedAsNotNull()
            }
            if type.isListType && sourceValue.type.isCollectionType {
              // The length of the source gives the length of the result.
              let sourceRange = sourceValue.unmarked().value.range
              result = result.refined {
                $0.limitLength(to: sourceRange.minimumLength...)
                if let maximum = sourceRange.maximumLength { $0.limitLength(to: ...maximum) }
              }
            }
            return HCLResult(result.withSameMarks(as: sourceValue), diagnostics: diagnostics)
          }
        }

        return self.iterate(
          sourceValue, sourceType, upgradedUnknown, context, diagnostics)
      }
    }

    /// The type of the result for a source of the type, from the type of
    /// each with an unknown element.
    private func resultType(
      _ sourceType: CtyType, _ context: HCLEvaluationContext?
    ) -> Trampoline<HCLResult<CtyType>> {
      .later {
        var child = HCLEvaluationContext.child(of: context)
        let symbol = ObjectIdentifier(self.item)
        if sourceType.isListType || sourceType.isSetType {
          child.anonymousSymbols = AnonymousSymbolBinding(
            symbol, .unknown(sourceType.elementType), next: child.anonymousSymbols)
          return HCLSyntax.evaluate(self.each, child).map { result in
            let (value, diagnostics) = result.pair
            return HCLResult(CtyType.list(value.type), diagnostics: diagnostics)
          }
        }
        if sourceType.isTupleType {
          let base = child.anonymousSymbols
          var resultTypes: [CtyType] = []
          var diagnostics = HCLDiagnostics()
          return Trampoline.forEach(sourceType.tupleElementTypes) { elementType in
            child.anonymousSymbols = AnonymousSymbolBinding(
              symbol, .unknown(elementType), next: base)
            return HCLSyntax.evaluate(self.each, child).map { result in
              let (value, itemDiagnostics) = result.pair
              diagnostics.append(contentsOf: itemDiagnostics)
              resultTypes.append(value.type)
            }
          }.map { _ in HCLResult(CtyType.tuple(resultTypes), diagnostics: diagnostics) }
        }
        // The upgrade of other values to tuples keeps this from happening.
        return .value(HCLResult(.dynamic))
      }
    }

    /// The result from the elements of a known source.
    private func iterate(
      _ sourceValue: CtyValue, _ sourceType: CtyType, _ upgradedUnknown: Bool,
      _ context: HCLEvaluationContext?, _ diagnostics: HCLDiagnostics
    ) -> Trampoline<Evaluation> {
      .later {
        var diagnostics = diagnostics
        // The result gets the marks of the source.
        let (source, marks) = sourceValue.unmarked()
        let elements = source.elements.map(\.value)
        // The item needs a context for its value.
        var itemContext = context ?? HCLEvaluationContext()
        let base = itemContext.anonymousSymbols
        let symbol = ObjectIdentifier(self.item)
        var values: [CtyValue] = []
        values.reserveCapacity(elements.count)
        var isKnown = true

        return Trampoline.forEach(elements) { element in
          itemContext.anonymousSymbols = AnonymousSymbolBinding(
            symbol, element, next: base)
          return HCLSyntax.evaluate(self.each, itemContext).map { result in
            let (value, itemDiagnostics) = result.pair
            diagnostics.append(contentsOf: itemDiagnostics)
            if itemDiagnostics.hasErrors {
              isKnown = false
            }
            values.append(value)
          }
        }.then { _ in
          if upgradedUnknown {
            return .value(HCLResult(CtyValue.dynamic.withMarks(marks), diagnostics: diagnostics))
          }

          if !isKnown {
            // The diagnostics of the result type are the same as those of
            // the iteration, so they are left out.
            return self.resultType(sourceType, context).map { result in
              let (type, _) = result.pair
              return HCLResult(CtyValue.unknown(type).withMarks(marks), diagnostics: diagnostics)
            }
          }

          guard sourceType.isListType || sourceType.isSetType else {
            return .value(
              HCLResult(CtyValue.tuple(values).withMarks(marks), diagnostics: diagnostics))
          }

          if values.isEmpty {
            return self.resultType(sourceType, context).map { result in
              let (type, typeDiagnostics) = result.pair
              diagnostics.append(contentsOf: typeDiagnostics)
              return HCLResult(
                CtyValue.emptyList(of: type.elementType).withMarks(marks), diagnostics: diagnostics)
            }
          }

          // A nested splat of scalar values can give elements of different
          // types. A list cannot hold them, so this is an error.
          guard let list = try? CtyValue.list(values) else {
            diagnostics.append(
              .error(
                "Invalid nested splat expressions",
                detail:
                  "The second level of splat expression produced elements of different types, so it isn't possible to construct a valid list to represent the top-level result.\n\nConsider using a for expression instead, to produce a tuple-typed result which can therefore have non-homogenous element types.",
                subject: self.each.range,
                // So that a renderer shows the source in its snippet too.
                context: self.range))
            return .value(HCLResult(.dynamic, diagnostics: diagnostics))
          }
          return .value(HCLResult(list.withMarks(marks), diagnostics: diagnostics))
        }
      }
    }

    /// The range of the marker.
    public var startRange: HCLRange { markerRange }

    /// The child nodes, in order.
    public var children: [any Node] { [source, each] }
  }

  /// A placeholder for the element in the expression of a splat expression.
  ///
  /// It has a value only while its splat expression evaluates. On its own
  /// it gives the dynamic unknown value.
  ///
  /// A context is a value, which holds the values of the symbols itself. So
  /// evaluations of the same tree in different contexts can run at the same
  /// time.
  public final class AnonymousSymbolExpression: Expression, Sendable {
    /// The range of the marker of the splat expression, `[*]` or `.*`.
    public let range: HCLRange

    /// A symbol with the range.
    public init(range: HCLRange = .unknown) {
      self.range = range
    }

    /// The element that the splat expression gives the symbol in the
    /// context, or the dynamic unknown value.
    public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
      let value = AnonymousSymbolBinding.value(
        of: ObjectIdentifier(self), in: context?.anonymousSymbols)
      return HCLResult(value ?? .dynamic)
    }

    /// The range of the marker of the splat expression, `[*]` or `.*`.
    public var startRange: HCLRange { range }

    /// The child nodes, in order.
    public var children: [any Node] { [] }
  }
}

extension HCLSyntax.SplatExpression {
  /// The splat expression as a traversal pattern, with a wildcard step for
  /// each `[*]`.
  ///
  /// The source must be a traversal pattern, and the expression for each
  /// element must be only relative traversals and more splat expressions
  /// that start from the element. The older attribute-only splat `.*` is
  /// never a traversal pattern.
  public var staticTraversalPattern: HCLTraversal? {
    if isAttributeOnly {
      return nil
    }
    guard var pattern = source.staticTraversalPattern else {
      return nil
    }
    // The parser puts the item where each element goes, so each step
    // after this must start from the item of the splat before it.
    var current = self
    while true {
      if current.isAttributeOnly {
        return nil
      }
      pattern.path.append(.splat(range: current.markerRange))
      if current.each === current.item {
        // No more steps.
        break
      }
      if let relative = current.each as? HCLSyntax.RelativeTraversalExpression,
        relative.source === current.item
      {
        // The rest of the pattern.
        pattern.path.append(contentsOf: relative.traversal)
        break
      }
      guard let next = current.each as? HCLSyntax.SplatExpression else {
        return nil
      }
      // A nested splat must start from the item, perhaps after a relative
      // traversal. `[*][*]` has no traversal between.
      if let relative = next.source as? HCLSyntax.RelativeTraversalExpression,
        relative.source === current.item
      {
        pattern.path.append(contentsOf: relative.traversal)
      } else if next.source !== current.item {
        return nil
      }
      current = next
    }
    return pattern
  }
}
