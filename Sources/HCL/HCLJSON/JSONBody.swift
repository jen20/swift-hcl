import Cty

extension HCLJSON {
  /// The body of a JSON file or block.
  struct Body: HCLBody {
    let tree: Tree
    let value: Node

    /// The attributes that a partial content call used, which the
    /// remaining body treats as missing.
    var hiddenAttributes: Set<String> = []

    func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
      var (content, hidden, diagnostics) = matchedContent(schema)

      var nameSuggestions: [String] = []
      for attributeSchema in schema.attributes where !hidden.contains(attributeSchema.name) {
        // Suggest only an attribute name that is not used yet.
        nameSuggestions.append(attributeSchema.name)
      }
      for blockSchema in schema.blocks {
        // A block can appear more than once, so its type name is always a
        // suggestion.
        nameSuggestions.append(blockSchema.type)
      }

      let (attributes, attributeDiagnostics) = collectDeepAttributes(value, labelName: nil).pair
      diagnostics.append(contentsOf: attributeDiagnostics)

      for attribute in attributes {
        let name = attribute.name
        // A "//" key in an object for a body is a comment.
        if name == "//" || hidden.contains(exactString: name) { continue }
        let suggestion = didYouMean(name, in: nameSuggestions) ?? ""
        diagnostics.append(
          .error(
            "Extraneous JSON object property",
            detail: "No argument or block type is named \(quoteString(name)).\(suggestion)",
            subject: attribute.nameRange, context: attribute.nameRange))
      }
      return HCLResult(content, diagnostics: diagnostics)
    }

    func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
      let (content, hidden, diagnostics) = matchedContent(schema)
      return HCLResult(
        HCLPartial(
          content: content, remainder: Body(tree: tree, value: value, hiddenAttributes: hidden)),
        diagnostics: diagnostics)
    }

    /// The content of the body for the schema, and the names that are hidden
    /// after this read: those that were hidden before and those that the
    /// schema found.
    private func matchedContent(_ schema: HCLBodySchema) -> (
      content: HCLBodyContent, hidden: Set<String>, diagnostics: HCLDiagnostics
    ) {
      var diagnostics: HCLDiagnostics = []
      let (attributes, attributeDiagnostics) = collectDeepAttributes(value, labelName: nil).pair
      diagnostics.append(contentsOf: attributeDiagnostics)

      var usedNames = hiddenAttributes
      var contentAttributes: [String: HCLAttribute] = [:]
      var contentBlocks: [HCLBlock] = []

      var attributeSchemas: [String: HCLAttributeSchema] = [:]
      var blockSchemas: [String: HCLBlockHeaderSchema] = [:]
      for attributeSchema in schema.attributes {
        attributeSchemas[attributeSchema.name] = attributeSchema
      }
      for blockSchema in schema.blocks {
        blockSchemas[blockSchema.type] = blockSchema
      }

      for attribute in attributes {
        let name = attribute.name
        // Compare the bytes of the names. Swift String == treats canonically
        // equivalent names as equal.
        if hiddenAttributes.contains(exactString: name) { continue }
        let attributeValue = tree.nodes[attribute.value]
        if let attributeSchema = attributeSchemas[exactKey: name] {
          if let existing = contentAttributes[name] {
            diagnostics.append(
              .error(
                "Duplicate argument",
                detail: "The argument \(quoteString(name)) was already set at \(existing.range).",
                subject: attribute.nameRange,
                context: attribute.nameRange))
            continue
          }
          contentAttributes[attributeSchema.name] = HCLAttribute(
            name: attributeSchema.name, expression: Expression(tree: tree, source: attributeValue),
            range: attribute.nameRange.extended(to: attributeValue.range),
            nameRange: attribute.nameRange)
          usedNames.insert(name)
        } else if let blockSchema = blockSchemas[exactKey: name] {
          diagnostics.append(
            contentsOf: unpackBlock(
              attributeValue, typeName: blockSchema.type, typeRange: attribute.nameRange,
              labelsLeft: blockSchema.labelNames[...], labelsUsed: [], labelRanges: [],
              blocks: &contentBlocks))
          usedNames.insert(name)
        }
        // PartialContent ignores anything that the schema does not define.
        // Content reports it.
      }

      diagnostics.append(
        contentsOf: SchemaMatcher.missingAttributes(
          schema, in: contentAttributes, at: missingItemRange))

      let content = HCLBodyContent(
        attributes: contentAttributes, blocks: contentBlocks, missingItemRange: missingItemRange)
      return (content, usedNames, diagnostics)
    }

    /// All the properties of the JSON object, as attributes.
    func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
      var diagnostics: HCLDiagnostics = []
      var attributes: [String: HCLAttribute] = [:]
      guard case .object(let object) = value else {
        diagnostics.append(
          .error(
            "Incorrect JSON value type",
            detail: "A JSON object is required here, setting the arguments for this block.",
            subject: value.startRange))
        return HCLResult(attributes, diagnostics: diagnostics)
      }

      for attribute in object.attributes {
        let name = attribute.name
        // A "//" key in an object for a body is a comment.
        if name == "//" || hiddenAttributes.contains(exactString: name) { continue }
        if let existing = attributes[name] {
          diagnostics.append(
            .error(
              "Duplicate attribute definition",
              detail: "The argument \(quoteString(name)) was already set at \(existing.range).",
              subject: attribute.nameRange))
          continue
        }
        let attributeValue = tree.nodes[attribute.value]
        attributes[name] = HCLAttribute(
          name: name, expression: Expression(tree: tree, source: attributeValue),
          range: attribute.nameRange.extended(to: attributeValue.range),
          nameRange: attribute.nameRange)
      }
      return HCLResult(attributes, diagnostics: diagnostics)
    }

    var missingItemRange: HCLRange {
      switch value {
      case .object(let object): object.closeRange
      case .array(let array): array.openRange
      // Only for invalid input, with partial results.
      default: value.startRange
      }
    }

    /// Adds the blocks of a JSON value to `blocks`: one level of objects
    /// for each label, then an object for one block or an array for
    /// several. The recursion is as deep as the labels of the schema.
    private func unpackBlock(
      _ value: Node, typeName: String, typeRange: HCLRange, labelsLeft: ArraySlice<String>,
      labelsUsed: [String], labelRanges: [HCLRange], blocks: inout [HCLBlock]
    ) -> HCLDiagnostics {
      var diagnostics: HCLDiagnostics = []
      if let labelName = labelsLeft.first {
        let (attributes, attributeDiagnostics) = collectDeepAttributes(value, labelName: labelName)
          .pair
        diagnostics.append(contentsOf: attributeDiagnostics)
        if attributes.isEmpty {
          diagnostics.append(
            .error(
              "Missing block label",
              detail:
                "At least one object property is required, whose name represents the \(typeName) block's \(labelName).",
              subject: value.startRange))
          return diagnostics
        }
        for attribute in attributes {
          diagnostics.append(
            contentsOf: unpackBlock(
              tree.nodes[attribute.value], typeName: typeName, typeRange: typeRange,
              labelsLeft: labelsLeft.dropFirst(), labelsUsed: labelsUsed + [attribute.name],
              labelRanges: labelRanges + [attribute.nameRange], blocks: &blocks))
        }
        return diagnostics
      }

      // All the labels are read: the value is the content of the block.
      switch value {
      case .null:
        // No block content.
        break
      case .object(let object):
        // One block.
        blocks.append(
          HCLBlock(
            type: typeName, labels: labelsUsed, body: Body(tree: tree, value: value),
            definitionRange: object.openRange, typeRange: typeRange, labelRanges: labelRanges,
            openBraceRange: object.openRange))
      case .array(let array):
        // A block for each element. An element can have the wrong type,
        // which the content methods of its body report.
        for element in array.values {
          blocks.append(
            HCLBlock(
              type: typeName, labels: labelsUsed,
              body: Body(tree: tree, value: tree.nodes[element]),
              definitionRange: array.openRange, typeRange: typeRange, labelRanges: labelRanges))
        }
      default:
        diagnostics.append(
          .error(
            "Incorrect JSON value type",
            detail:
              "Either a JSON object or a JSON array is required, representing the contents of one or more \(quoteString(typeName)) blocks.",
            subject: value.startRange))
      }
      return diagnostics
    }

    /// The attributes of an object, or of each object in an array, in
    /// order. A null value has none.
    ///
    /// It is for objects that are bodies or labels of a block. With
    /// `labelName`, the messages are about labels, not about attributes and
    /// child blocks.
    private func collectDeepAttributes(
      _ value: Node, labelName: String?
    ) -> HCLResult<[ObjectAttribute]> {
      var diagnostics: HCLDiagnostics = []
      var attributes: [ObjectAttribute] = []
      switch value {
      case .null:
        break
      case .object(let object):
        attributes.append(contentsOf: object.attributes)
      case .array(let array):
        for element in array.values {
          let element = tree.nodes[element]
          if case .object(let object) = element {
            attributes.append(contentsOf: object.attributes)
            continue
          }
          let detail =
            if let labelName {
              "A JSON object is required here, to specify \(labelName) labels for this block."
            } else {
              "A JSON object is required here, to define arguments and child blocks."
            }
          diagnostics.append(
            .error(
              "Incorrect JSON value type", detail: detail,
              subject: element.startRange))
        }
      default:
        let detail =
          if let labelName {
            "Either a JSON object or JSON array of objects is required here, to specify \(labelName) labels for this block."
          } else {
            "Either a JSON object or JSON array of objects is required here, to define arguments and child blocks."
          }
        diagnostics.append(
          .error(
            "Incorrect JSON value type", detail: detail,
            subject: value.startRange))
      }
      return HCLResult(attributes, diagnostics: diagnostics)
    }
  }

  /// An expression in a JSON file.
  struct Expression: HCLExpression {
    let tree: Tree
    let source: Node

    /// The value of the JSON. With an evaluation context, each string is a
    /// template in the native syntax, and so is each object key. Without
    /// one, a string is its literal text.
    func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
      evaluate(source, context).run()
    }

    private typealias Evaluation = HCLResult<CtyValue>

    private func evaluate(_ node: Node, _ context: HCLEvaluationContext?) -> Trampoline<Evaluation>
    {
      .later {
        switch node {
        case .string(let string, let range):
          return .value(stringValue(string, range, context))
        case .number(let number, _):
          return .value(HCLResult(number))
        case .boolean(let bool, _):
          return .value(HCLResult(.bool(bool)))
        case .array(let array):
          var diagnostics: HCLDiagnostics = []
          var values: [CtyValue] = []
          return Trampoline.forEach(array.values) { index in
            let element = tree.nodes[index]
            return evaluate(element, context).map { result in
              let (value, valueDiagnostics) = result.pair
              values.append(value)
              diagnostics.append(contentsOf: valueDiagnostics)
            }
          }.map { HCLResult(.tuple(values), diagnostics: diagnostics) }
        case .object(let object):
          return evaluateObject(node, object, context)
        case .null:
          return .value(HCLResult(.null(.dynamic)))
        case .invalid:
          // A tree with invalid nodes can still be evaluated in part.
          return .value(HCLResult(.dynamic))
        }
      }
    }

    private func evaluateObject(
      _ node: Node, _ object: ObjectValue, _ context: HCLEvaluationContext?
    ) -> Trampoline<Evaluation> {
      var diagnostics: HCLDiagnostics = []
      var attributes: [String: CtyValue] = [:]
      var attributeRanges: [String: HCLRange] = [:]
      var keyMarks = CtyValueMarks()
      var known = true
      return Trampoline.forEach(object.attributes) { attribute in
        // Here a key can have interpolations too, in a template, as an
        // object expression of the native syntax can have a dynamic key.
        // The contents of a block cannot.
        var (name, nameDiagnostics) = stringValue(attribute.name, attribute.nameRange, context).pair
        let valueNode = tree.nodes[attribute.value]
        let valueExpression = Expression(tree: tree, source: valueNode)
        return evaluate(valueNode, context).map { result in
          let (value, valueDiagnostics) = result.pair
          diagnostics.append(contentsOf: nameDiagnostics)
          diagnostics.append(contentsOf: valueDiagnostics)

          // The key loses its marks and the object gets them, as in an
          // object of the native syntax.
          let marks: CtyValueMarks
          (name, marks) = name.unmarked()
          keyMarks.formUnion(marks)
          do {
            name = try name.converted(to: .string)
          } catch {
            diagnostics.append(
              .error(
                "Invalid object key expression",
                detail: "Cannot use this expression as an object key: \(error).",
                subject: attribute.nameRange, expression: valueExpression,
                evaluationContext: context))
            return
          }
          if name.isNull {
            diagnostics.append(
              .error(
                "Invalid object key expression",
                detail: "Cannot use null value as an object key.", subject: attribute.nameRange,
                expression: valueExpression, evaluationContext: context))
            return
          }
          if !name.isKnown {
            // Without the key, the type of the object is unknown, so the
            // result is the dynamic value, as in the native syntax. The
            // loop goes on to find errors in the other attributes.
            known = false
            return
          }
          let nameString = name.stringValue
          if attributes[nameString] != nil {
            // A marked name can be sensitive, also if only the other
            // attribute has the marks. The diagnostic then has no context,
            // whose variables can have the same value.
            let attributeText =
              keyMarks.isEmpty
              ? "An attribute named \(quoteString(nameString))" : "An attribute with the same name"
            diagnostics.append(
              .error(
                "Duplicate object attribute",
                detail:
                  "\(attributeText) was already defined at \(attributeRanges[nameString]!).",
                subject: attribute.nameRange, expression: Expression(tree: tree, source: node),
                evaluationContext: keyMarks.isEmpty ? context : nil))
            return
          }
          attributes[nameString] = value
          attributeRanges[nameString] = attribute.nameRange
        }
      }.map {
        // An unknown key means that the type of the object is unknown.
        HCLResult(
          (known ? CtyValue.object(attributes) : .dynamic).withMarks(keyMarks),
          diagnostics: diagnostics)
      }
    }

    /// The value of a JSON string: a template with an evaluation context,
    /// else the literal text.
    private func stringValue(
      _ string: String, _ range: HCLRange, _ context: HCLEvaluationContext?
    ) -> Evaluation {
      guard let context else {
        // No context: interpolations are not allowed, and the string is
        // the value as it is.
        return HCLResult(.string(string))
      }
      var (template, diagnostics) = parseTemplate(string, range).pair
      if diagnostics.hasErrors {
        return HCLResult(.dynamic, diagnostics: diagnostics)
      }
      let (value, evaluationDiagnostics) = template.evaluate(in: context).pair
      diagnostics.append(contentsOf: evaluationDiagnostics)
      return HCLResult(value, diagnostics: diagnostics)
    }

    /// The string as a template in the native syntax. The positions are
    /// not exact, because the template parser cannot see the escapes that
    /// the JSON parser removed.
    private func parseTemplate(
      _ string: String, _ range: HCLRange
    ) -> HCLResult<any HCLSyntax.Expression> {
      HCLSyntax.parseTemplate(
        Array(string.utf8), filename: range.filename,
        // After the opening quote.
        start: range.start.advanced(bytes: 1, columns: 1))
    }

    /// The variables in the templates of the strings and object keys.
    var variables: [HCLTraversal] {
      var variables: [HCLTraversal] = []
      // The nodes still to visit, the next one last.
      var stack: [Node] = [source]
      while let node = stack.popLast() {
        switch node {
        case .string(let string, let range):
          let (template, diagnostics) = parseTemplate(string, range).pair
          if !diagnostics.hasErrors {
            variables.append(contentsOf: template.variables)
          }
        case .array(let array):
          stack.append(contentsOf: array.values.reversed().map { tree.nodes[$0] })
        case .object(let object):
          for attribute in object.attributes.reversed() {
            // The key is a template in this context.
            stack.append(tree.nodes[attribute.value])
            stack.append(.string(attribute.name, range: attribute.nameRange))
          }
        default:
          break
        }
      }
      return variables
    }

    var range: HCLRange { source.range }

    var startRange: HCLRange { source.startRange }

    /// A string as an absolute traversal in the native syntax, such as
    /// `"var.region"`.
    var staticTraversal: HCLTraversal? {
      guard case .string(let string, let range) = source else { return nil }
      let (traversal, diagnostics) = HCLSyntax.parseAbsoluteTraversal(
        Array(string.utf8), filename: range.filename, start: range.start
      ).pair
      return diagnostics.hasErrors ? nil : traversal
    }

    /// A string as an absolute traversal pattern in the native syntax, such
    /// as `"foo[*].bar"`.
    var staticTraversalPattern: HCLTraversal? {
      guard case .string(let string, let range) = source else { return nil }
      let (traversal, diagnostics) = HCLSyntax.parseAbsoluteTraversalPattern(
        Array(string.utf8), filename: range.filename, start: range.start
      ).pair
      return diagnostics.hasErrors ? nil : traversal
    }

    /// A string as a function call in the native syntax.
    var staticCall: HCLStaticCall? {
      guard case .string(let string, let range) = source else { return nil }
      let (expression, diagnostics) = HCLSyntax.parseExpression(
        Array(string.utf8), filename: range.filename, start: range.start
      ).pair
      return diagnostics.hasErrors ? nil : expression.staticCall
    }

    /// The elements of an array.
    var staticElements: [any HCLExpression]? {
      guard case .array(let array) = source else { return nil }
      return array.values.map { Expression(tree: tree, source: tree.nodes[$0]) }
    }

    /// The properties of an object. Each key is a string expression.
    var staticPairs: [HCLKeyValuePair]? {
      guard case .object(let object) = source else { return nil }
      return object.attributes.map { attribute in
        HCLKeyValuePair(
          key: Expression(tree: tree, source: .string(attribute.name, range: attribute.nameRange)),
          value: Expression(tree: tree, source: tree.nodes[attribute.value]))
      }
    }
  }
}
