import Cty
import HCL

private let invalidTypeSummary = "Invalid type specification"

/// The result of `getType`.
private typealias GetTypeResult = HCLResult<HCLTypeExpression.Constraint>

extension HCLTypeExpression {
  /// The implementation of ``type(_:)``, ``typeConstraint(_:)`` and
  /// ``typeConstraintAndDefaults(_:)``. With `constraint`, the keyword
  /// `any` can take the place of a type. With `withDefaults`, the
  /// `optional` modifier takes a default value as a second argument.
  ///
  /// The recursion into the element types runs on a trampoline, because the
  /// input sets its depth.
  static func getType(
    _ expression: any HCLExpression, constraint: Bool, withDefaults: Bool
  ) -> HCLResult<Constraint> {
    getTypeStep(expression, constraint, withDefaults).run()
  }
}

/// A result with no defaults and one error about the type.
private func invalidType(
  _ detail: String, subject: HCLRange?, context: HCLRange? = nil
) -> Trampoline<GetTypeResult> {
  .value(
    HCLResult(
      HCLTypeExpression.Constraint(type: .dynamic),
      diagnostics: [
        .error(
          invalidTypeSummary, detail: detail, subject: subject,
          context: context)
      ]))
}

private func getTypeStep(
  _ expression: any HCLExpression, _ constraint: Bool, _ withDefaults: Bool
) -> Trampoline<GetTypeResult> {
  .later {
    if let keyword = expression.staticKeyword {
      switch keyword {
      case "bool":
        return .value(HCLResult(HCLTypeExpression.Constraint(type: .bool)))
      case "string":
        return .value(HCLResult(HCLTypeExpression.Constraint(type: .string)))
      case "number":
        return .value(HCLResult(HCLTypeExpression.Constraint(type: .number)))
      case "any":
        if constraint {
          return .value(HCLResult(HCLTypeExpression.Constraint(type: .dynamic)))
        }
        return invalidType(
          "The keyword \(quoteString(keyword)) cannot be used in this type specification: an exact type is required.",
          subject: expression.range)
      case "list", "map", "set":
        return invalidType(
          "The \(keyword) type constructor requires one argument specifying the element type.",
          subject: expression.range)
      case "object":
        return invalidType(
          "The object type constructor requires one argument specifying the attribute types and values as a map.",
          subject: expression.range)
      case "tuple":
        return invalidType(
          "The tuple type constructor requires one argument specifying the element types as a list.",
          subject: expression.range)
      default:
        return invalidType(
          "The keyword \(quoteString(keyword)) is not a valid type specification.",
          subject: expression.range)
      }
    }

    guard let call = expression.staticCall else {
      return invalidType(
        "A type specification is either a primitive type keyword (bool, number, string) or a complex type constructor call, like list(string).",
        subject: expression.range)
    }

    switch call.name {
    case "bool", "string", "number":
      return invalidType(
        "Primitive type keyword \(quoteString(call.name)) does not expect arguments.",
        subject: call.argumentsRange)
    case "any":
      return invalidType(
        "Type constraint keyword \(quoteString(call.name)) does not expect arguments.",
        subject: call.argumentsRange)
    default:
      break
    }

    if call.arguments.count != 1 {
      let contextRange = call.argumentsRange
      var subjectRange = call.argumentsRange
      if call.arguments.count > 1 {
        // With too many arguments, the subject is the extra arguments.
        subjectRange = call.arguments[1].range.extended(to: call.arguments.last!.range)
      }

      switch call.name {
      case "list", "set", "map":
        return invalidType(
          "The \(call.name) type constructor requires one argument specifying the element type.",
          subject: subjectRange, context: contextRange)
      case "object":
        return invalidType(
          "The object type constructor requires one argument specifying the attribute types and values as a map.",
          subject: subjectRange, context: contextRange)
      case "tuple":
        return invalidType(
          "The tuple type constructor requires one argument specifying the element types as a list.",
          subject: subjectRange, context: contextRange)
      default:
        break
      }
    }

    switch call.name {
    case "list":
      return getTypeStep(call.arguments[0], constraint, withDefaults).map { result in
        let type = CtyType.list(result.value.type)
        return HCLResult(
          HCLTypeExpression.Constraint(
            type: type, defaults: collectionDefaults(type, result.value.defaults)),
          diagnostics: result.diagnostics)
      }
    case "set":
      return getTypeStep(call.arguments[0], constraint, withDefaults).map { result in
        let type = CtyType.set(result.value.type)
        return HCLResult(
          HCLTypeExpression.Constraint(
            type: type, defaults: collectionDefaults(type, result.value.defaults)),
          diagnostics: result.diagnostics)
      }
    case "map":
      return getTypeStep(call.arguments[0], constraint, withDefaults).map { result in
        let type = CtyType.map(result.value.type)
        return HCLResult(
          HCLTypeExpression.Constraint(
            type: type, defaults: collectionDefaults(type, result.value.defaults)),
          diagnostics: result.diagnostics)
      }
    case "object":
      guard let attributeDefinitions = call.arguments[0].staticPairs else {
        return invalidType(
          "Object type constructor requires a map whose keys are attribute names and whose values are the corresponding attribute types.",
          subject: call.arguments[0].range, context: expression.range)
      }
      return objectType(
        expression, attributeDefinitions, constraint: constraint, withDefaults: withDefaults)
    case "tuple":
      guard let elementDefinitions = call.arguments[0].staticElements else {
        return invalidType(
          "Tuple type constructor requires a list of element types.",
          subject: call.arguments[0].range, context: expression.range)
      }
      return tupleType(elementDefinitions, constraint: constraint, withDefaults: withDefaults)
    case "optional":
      return invalidType(
        "Keyword \(quoteString(call.name)) is valid only as a modifier for object type attributes.",
        subject: call.nameRange)
    default:
      // The argument count is not checked on this path, so do not read
      // call.arguments.
      return invalidType(
        "Keyword \(quoteString(call.name)) is not a valid type constructor.",
        subject: expression.range)
    }
  }
}

/// The state of the object type that `objectType` builds, one attribute
/// at a time.
///
/// It is a class because the deferred steps of a trampoline share it.
private final class ObjectTypeBuilder {
  var attributeTypes: [String: CtyType] = [:]
  var defaultValues: [String: CtyValue] = [:]
  var children: [HCLTypeExpression.Defaults.Child: HCLTypeExpression.Defaults] = [:]
  var optionalAttributes: Set<String> = []
  var diagnostics = HCLDiagnostics()
}

/// The `object` case of `getType`.
private func objectType(
  _ expression: any HCLExpression, _ attributeDefinitions: [HCLKeyValuePair],
  constraint: Bool, withDefaults: Bool
) -> Trampoline<GetTypeResult> {
  let builder = ObjectTypeBuilder()
  return Trampoline.forEach(attributeDefinitions) { attributeDefinition in
    return objectAttribute(
      expression, attributeDefinition, builder, constraint: constraint, withDefaults: withDefaults
    )
  }.map {
    let type = CtyType.object(builder.attributeTypes, optional: builder.optionalAttributes)
    return HCLResult(
      HCLTypeExpression.Constraint(
        type: type, defaults: structuredDefaults(type, builder.defaultValues, builder.children)),
      diagnostics: builder.diagnostics)
  }
}

/// One attribute of the `object` case: the body of its loop.
private func objectAttribute(
  _ expression: any HCLExpression, _ attributeDefinition: HCLKeyValuePair,
  _ builder: ObjectTypeBuilder, constraint: Bool, withDefaults: Bool
) -> Trampoline<Void> {
  guard let attributeName = attributeDefinition.key.staticKeyword, !attributeName.isEmpty
  else {
    builder.diagnostics.append(
      .error(
        invalidTypeSummary,
        detail: "Object constructor map keys must be attribute names.",
        subject: attributeDefinition.key.range, context: expression.range))
    return .value(())
  }

  if builder.attributeTypes[attributeName] != nil {
    builder.diagnostics.append(
      .error(
        invalidTypeSummary,
        detail: "Object constructor map keys must be unique.",
        subject: attributeDefinition.key.range, context: expression.range))
    return .value(())
  }

  var attributeTypeExpression = attributeDefinition.value

  // The modifier optional(...) around the attribute type makes the
  // attribute optional.
  var defaultExpression: (any HCLExpression)?
  if let call = attributeTypeExpression.staticCall, call.name == "optional" {
    if call.arguments.isEmpty {
      builder.diagnostics.append(
        .error(
          invalidTypeSummary,
          detail: "Optional attribute modifier requires the attribute type as its argument.",
          subject: call.argumentsRange, context: attributeTypeExpression.range))
      return .value(())
    }
    if constraint {
      if withDefaults {
        switch call.arguments.count {
        case 2:
          defaultExpression = call.arguments[1]
          let (defaultValue, defaultDiagnostics) = call.arguments[1].evaluate().pair
          builder.diagnostics.append(contentsOf: defaultDiagnostics)
          if !defaultDiagnostics.hasErrors {
            builder.optionalAttributes.insert(attributeName)
            builder.defaultValues[attributeName] = defaultValue
          }
        case 1:
          builder.optionalAttributes.insert(attributeName)
        default:
          builder.diagnostics.append(
            .error(
              invalidTypeSummary,
              detail:
                "Optional attribute modifier expects at most two arguments: the attribute type, and a default value.",
              subject: call.argumentsRange, context: attributeTypeExpression.range))
        }
      } else {
        if call.arguments.count == 1 {
          builder.optionalAttributes.insert(attributeName)
        } else {
          builder.diagnostics.append(
            .error(
              invalidTypeSummary,
              detail:
                "Optional attribute modifier expects only one argument: the attribute type.",
              subject: call.argumentsRange, context: attributeTypeExpression.range))
        }
      }
    } else {
      builder.diagnostics.append(
        .error(
          invalidTypeSummary,
          detail: "Optional attribute modifier is only for type constraints, not for exact types.",
          subject: call.nameRange, context: attributeTypeExpression.range))
    }
    attributeTypeExpression = call.arguments[0]
  }

  return getTypeStep(attributeTypeExpression, constraint, withDefaults).map { result in
    builder.diagnostics.append(contentsOf: result.diagnostics)

    // If a default is set for an optional attribute, verify that it is
    // convertible to the attribute type.
    if let defaultValue = builder.defaultValues[attributeName] {
      do {
        builder.defaultValues[attributeName] = try defaultValue.converted(to: result.value.type)
      } catch {
        builder.diagnostics.append(
          .error(
            "Invalid default value for optional attribute",
            detail:
              "This default value is not compatible with the attribute's type constraint: \(error).",
            subject: defaultExpression!.range))
        builder.defaultValues[attributeName] = nil
      }
    }

    builder.attributeTypes[attributeName] = result.value.type
    if let defaults = result.value.defaults {
      builder.children[.attribute(attributeName)] = defaults
    }
  }
}

/// The `tuple` case of `getType`.
private func tupleType(
  _ elementDefinitions: [any HCLExpression], constraint: Bool, withDefaults: Bool
) -> Trampoline<GetTypeResult> {
  var elementTypes: [CtyType] = []
  elementTypes.reserveCapacity(elementDefinitions.count)
  var children: [HCLTypeExpression.Defaults.Child: HCLTypeExpression.Defaults] = [:]
  var diagnostics = HCLDiagnostics()
  return Trampoline.forEach(elementDefinitions.enumerated()) { index, elementDefinition in
    return getTypeStep(elementDefinition, constraint, withDefaults).map {
      result in
      diagnostics.append(contentsOf: result.diagnostics)
      elementTypes.append(result.value.type)
      if let defaults = result.value.defaults {
        children[.index(index)] = defaults
      }
    }
  }.map {
    let type = CtyType.tuple(elementTypes)
    return HCLResult(
      HCLTypeExpression.Constraint(type: type, defaults: structuredDefaults(type, [:], children)),
      diagnostics: diagnostics)
  }
}

private func collectionDefaults(
  _ type: CtyType, _ defaults: HCLTypeExpression.Defaults?
) -> HCLTypeExpression.Defaults? {
  guard let defaults else { return nil }
  return HCLTypeExpression.Defaults(type: type, children: [.element: defaults])
}

private func structuredDefaults(
  _ type: CtyType, _ defaultValues: [String: CtyValue],
  _ children: [HCLTypeExpression.Defaults.Child: HCLTypeExpression.Defaults]
) -> HCLTypeExpression.Defaults? {
  if defaultValues.isEmpty && children.isEmpty {
    return nil
  }
  return HCLTypeExpression.Defaults(type: type, defaultValues: defaultValues, children: children)
}
