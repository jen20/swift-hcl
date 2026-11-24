import Cty
import HCL

/// The arguments of a dynamic block, decoded.
struct ExpandSpec {
  let blockType: String
  let blockTypeRange: HCLRange
  let definitionRange: HCLRange
  let forEachValue: CtyValue
  let iteratorName: String
  let labelExpressions: [any HCLExpression]
  let contentBody: any HCLBody

  /// A block of the expanded type in the scope of an iteration, with its labels
  /// evaluated, or `nil` if a label is not valid.
  func newBlock(
    _ scope: IteratorScope, _ context: HCLEvaluationContext?
  ) -> HCLResult<HCLBlock?> {
    var diagnostics = HCLDiagnostics()
    var labels: [String] = []
    var labelRanges: [HCLRange] = []
    let labelContext = scope.evaluationContext(context)
    for labelExpression in labelExpressions {
      let (rawValue, labelDiagnostics) = labelExpression.evaluate(in: labelContext).pair
      diagnostics.append(contentsOf: labelDiagnostics)
      if labelDiagnostics.hasErrors {
        return HCLResult(nil, diagnostics: diagnostics)
      }

      func invalid(_ detail: String) -> HCLResult<HCLBlock?> {
        diagnostics.append(
          .error(
            "Invalid dynamic block label", detail: detail,
            subject: labelExpression.range, expression: labelExpression,
            evaluationContext: labelContext))
        return HCLResult(nil, diagnostics: diagnostics)
      }

      let labelValue: CtyValue
      do {
        labelValue = try rawValue.converted(to: .string)
      } catch {
        return invalid("Cannot use this value as a dynamic block label: \(error).")
      }
      if labelValue.isNull {
        return invalid("Cannot use a null value as a dynamic block label.")
      }
      if !labelValue.isKnown {
        return invalid(
          "This value is not yet known. Dynamic block labels must be immediately-known values.")
      }
      if labelValue.isMarked {
        // HCL has no words for the meaning of each kind of mark, but a
        // label must be a known string with no marks.
        return invalid(
          "This value has dynamic marks that make it unsuitable for use as a block label.")
      }

      labels.append(labelValue.stringValue)
      labelRanges.append(labelExpression.range)
    }

    let block = HCLBlock(
      type: blockType, labels: labels, body: contentBody, definitionRange: definitionRange,
      typeRange: blockTypeRange, labelRanges: labelRanges)
    return HCLResult(block, diagnostics: diagnostics)
  }
}

extension ExpandBody {
  /// The arguments of a dynamic block for the block type of the schema,
  /// or `nil` with error diagnostics.
  func decodeSpec(
    _ blockSchema: HCLBlockHeaderSchema, _ rawSpec: HCLBlock
  ) -> HCLResult<ExpandSpec?> {
    let schema =
      blockSchema.labelNames.isEmpty ? dynamicBlockBodySchemaNoLabels : dynamicBlockBodySchemaLabels
    let (specContent, specDiagnostics) = rawSpec.body.content(matching: schema).pair
    var diagnostics = specDiagnostics
    if specDiagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }

    // The iterator argument.

    var iteratorName = blockSchema.type
    if let iteratorAttribute = specContent.attributes["iterator"] {
      let traversal: HCLTraversal
      do {
        traversal = try iteratorAttribute.expression.requireStaticTraversal()
      } catch {
        return HCLResult(nil, diagnostics: diagnostics + error)
      }
      if !traversal.path.isEmpty {
        diagnostics.append(
          .error(
            "Invalid dynamic iterator name",
            detail: "Dynamic iterator must be a single variable name.",
            subject: traversal.sourceRange))
        return HCLResult(nil, diagnostics: diagnostics)
      }
      iteratorName = traversal.rootName
    }

    // The for_each argument.

    let eachAttribute = specContent.attributes["for_each"]!
    let (eachValue, eachDiagnostics) = eachAttribute.expression.evaluate(in: forEachContext).pair
    diagnostics.append(contentsOf: eachDiagnostics)
    if diagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }
    if let checkForEach {
      let moreDiagnostics = checkForEach(eachValue, eachAttribute.expression, forEachContext)
      diagnostics.append(contentsOf: moreDiagnostics)
      if moreDiagnostics.hasErrors {
        return HCLResult(nil, diagnostics: diagnostics)
      }
    }

    let unmarkedEachValue = eachValue.unmarked().value
    // A dynamic type is null, checked below, or unknown, which the
    // content functions of ExpandBody handle.
    if !unmarkedEachValue.canIterateElements && unmarkedEachValue.type != .dynamic {
      diagnostics.append(
        .error(
          "Invalid dynamic for_each value",
          detail:
            "Cannot use a \(eachValue.type.friendlyName) value in for_each. An iterable collection is required.",
          subject: eachAttribute.expression.range, expression: eachAttribute.expression,
          evaluationContext: forEachContext))
      return HCLResult(nil, diagnostics: diagnostics)
    }
    if unmarkedEachValue.isNull {
      diagnostics.append(
        .error(
          "Invalid dynamic for_each value",
          detail: "Cannot use a null value in for_each.",
          subject: eachAttribute.expression.range, expression: eachAttribute.expression,
          evaluationContext: forEachContext))
      return HCLResult(nil, diagnostics: diagnostics)
    }

    // The labels argument.

    var labelExpressions: [any HCLExpression] = []
    if let labelsAttribute = specContent.attributes["labels"] {
      do {
        labelExpressions = try labelsAttribute.expression.requireStaticElements()
      } catch {
        return HCLResult(nil, diagnostics: diagnostics + error)
      }

      let labelCount = blockSchema.labelNames.count
      let detail = "Blocks of type \(quoteString(blockSchema.type)) require \(labelCount) label(s)."
      if labelExpressions.count > labelCount {
        diagnostics.append(
          .error(
            "Extraneous dynamic block label", detail: detail,
            subject: labelExpressions[labelCount].range))
        return HCLResult(nil, diagnostics: diagnostics)
      } else if labelExpressions.count < labelCount {
        diagnostics.append(
          .error(
            "Insufficient dynamic block labels", detail: detail,
            subject: labelsAttribute.expression.range))
        return HCLResult(nil, diagnostics: diagnostics)
      }
    }

    // The schema asks only for blocks of type "content".
    if specContent.blocks.isEmpty {
      diagnostics.append(
        .error(
          "Missing dynamic content block",
          detail:
            "A dynamic block must have a nested block of type \"content\" to describe the body of each generated block.",
          subject: specContent.missingItemRange))
      return HCLResult(nil, diagnostics: diagnostics)
    }
    if specContent.blocks.count > 1 {
      diagnostics.append(
        .error(
          "Extraneous dynamic content block",
          detail: "Only one nested content block is allowed for each dynamic block.",
          subject: specContent.blocks[1].definitionRange))
      return HCLResult(nil, diagnostics: diagnostics)
    }

    let spec = ExpandSpec(
      blockType: blockSchema.type, blockTypeRange: rawSpec.labelRanges[0],
      definitionRange: rawSpec.definitionRange, forEachValue: eachValue, iteratorName: iteratorName,
      labelExpressions: labelExpressions, contentBody: specContent.blocks[0].body)
    return HCLResult(spec, diagnostics: diagnostics)
  }
}
