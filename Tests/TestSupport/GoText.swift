import Cty

// The text of types as the Go code that makes them, such as `cty.String`. The expected results of the tests come from the Go
// version of cty in this form.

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
