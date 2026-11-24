import Cty

// The text of values, types and paths as the Go code that makes them, such
// as `cty.StringVal("a")`. The expected results of the tests come from the Go
// version of cty in this form.

/// The Go code that makes the value.
package func goText(_ value: CtyValue) -> String {
  if value.isMarked {
    let (unmarked, marks) = value.unmarked()
    let bases = marks.map { String(reflecting: $0.base) }
    let suffix =
      bases.count == 1
      ? ".Mark(\(bases[0]))"
      : ".WithMarks(cty.NewValueMarks(\(bases.joined(separator: ", "))))"
    return goText(unmarked) + suffix
  }
  let type = value.type
  if value.isNull { return "cty.NullVal(\(goText(type)))" }
  if value == .dynamic { return "cty.DynamicVal" }

  switch value.storage {
  case .unknown(let unknown):
    let calls = unknown.refinement.map(goText)
    let suffix =
      calls == ".NotNull()" ? ".RefineNotNull()" : calls.map { ".Refine()\($0).NewValue()" }
    return "cty.UnknownVal(\(goText(type)))\(suffix ?? "")"
  case .bool(let bool):
    return bool ? "cty.True" : "cty.False"
  case .number(let number, _):
    if number.isInteger {
      return "cty.NumberIntVal(\(number.text(format: "g")))"
    }
    let (double, accuracy) = number.double
    if accuracy == .exact {
      return "cty.NumberFloatVal(\(BigNumber.Float(double).text(format: "g")))"
    }
    return "cty.MustParseNumberVal(\(quoteString(number.text(format: "f"))))"
  case .string(let string):
    return "cty.StringVal(\(quoteString(string)))"
  case .capsule(let box):
    return type.capsuleOperations.describe?(box.value)
      ?? "cty.CapsuleVal(\(goText(type)), \(String(reflecting: box.value)))"
  default:
    break
  }

  let elements = Array(value.elements)
  let slice = "[]cty.Value{\(elements.map { goText($0.value) }.joined(separator: ", "))}"
  var map: String {
    let entries = elements.map { "\(quoteString($0.key.stringValue)):\(goText($0.value))" }
    return "map[string]cty.Value{\(entries.joined(separator: ", "))}"
  }
  switch type.kind {
  case .set(let element):
    return elements.isEmpty ? "cty.SetValEmpty(\(goText(element)))" : "cty.SetVal(\(slice))"
  case .list(let element):
    return elements.isEmpty ? "cty.ListValEmpty(\(goText(element)))" : "cty.ListVal(\(slice))"
  case .map(let element):
    return elements.isEmpty ? "cty.MapValEmpty(\(goText(element)))" : "cty.MapVal(\(map))"
  case .tuple:
    return elements.isEmpty ? "cty.EmptyTupleVal" : "cty.TupleVal(\(slice))"
  default:
    return elements.isEmpty ? "cty.EmptyObjectVal" : "cty.ObjectVal(\(map))"
  }
}

/// The Go code that makes the type.
package func goText(_ type: CtyType) -> String {
  switch type.kind {
  case .bool: return "cty.Bool"
  case .number: return "cty.Number"
  case .string: return "cty.String"
  case .dynamic: return "cty.DynamicPseudoType"
  case .list(let element): return "cty.List(\(goText(element)))"
  case .set(let element): return "cty.Set(\(goText(element)))"
  case .map(let element): return "cty.Map(\(goText(element)))"
  case .tuple(let elements):
    if elements.isEmpty { return "cty.EmptyTuple" }
    return "cty.Tuple([]cty.Type{\(elements.map(goText).joined(separator: ", "))})"
  case .object(let object):
    let attributes = object.sortedAttributes
    if attributes.isEmpty { return "cty.EmptyObject" }
    let entries = attributes.map { "\(quoteString($0.name)):\(goText($0.type))" }
    let map = "map[string]cty.Type{\(entries.joined(separator: ", "))}"
    if object.optionalAttributes.isEmpty { return "cty.Object(\(map))" }
    let optional = object.optionalAttributes.sorted(by: utf8Less).map(quoteString)
    return "cty.ObjectWithOptionalAttrs(\(map), []string{\(optional.joined(separator: ", "))})"
  case .capsule(let capsule):
    return "cty.Capsule(\(quoteString(capsule.name)), \(capsule.nativeType).self)"
  }
}

/// The Go code that makes the path.
package func goText(_ path: CtyPath) -> String {
  if path.steps.isEmpty { return "cty.Path(nil)" }
  return "cty.Path{\(path.steps.map(goText).joined(separator: ", "))}"
}

/// The Go code that makes the step.
package func goText(_ step: CtyPathStep) -> String {
  switch step {
  case .index(let key): "cty.IndexStep{Key:\(goText(key))}"
  case .attribute(let name): "cty.GetAttrStep{Name:\(quoteString(name))}"
  }
}

/// The Go calls that make the refinements, such as `.NotNull()`.
private func goText(_ refinement: Refinement) -> String {
  var text =
    switch refinement.isNull {
    case .false: ".NotNull()"
    case .true: ".Null()"
    case .unknown: ""
    }
  switch refinement.kind {
  case .nullable:
    break
  case .string(let prefix):
    if !prefix.isEmpty { text += ".StringPrefixFull(\(quoteString(prefix)))" }
  case .number(let bounds):
    if let min = bounds.min, !min.isIdentical(to: .negativeInfinity) {
      text += ".NumberLowerBound(\(goText(min)), \(bounds.minInclusive))"
    }
    if let max = bounds.max, !max.isIdentical(to: .positiveInfinity) {
      text += ".NumberUpperBound(\(goText(max)), \(bounds.maxInclusive))"
    }
  case .collection(let minLength, let maxLength):
    if minLength != 0 { text += ".CollectionLengthLowerBound(\(minLength))" }
    if maxLength != Int.max { text += ".CollectionLengthUpperBound(\(maxLength))" }
  }
  return text
}

/// The message of the error, without the path or the argument that it is
/// about.
package func errorText(_ error: any Error) -> String {
  switch error {
  case let error as CtyPathError: errorText(error.underlying)
  case let error as CtyFunction.ArgumentError: errorText(error.underlying)
  default: "\(error)"
  }
}
