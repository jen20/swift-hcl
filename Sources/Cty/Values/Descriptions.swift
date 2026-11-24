// The texts that types, values and paths print as. Each walk keeps its work
// on the heap, so it works at any depth.

/// The text of a tree of items, made from a stack of the parts still to
/// write.
private struct TextWriter<Item> {
  enum Part {
    case item(Item)
    case text(String)
  }

  private(set) var text = ""
  private var stack: [Part]

  init(_ item: Item) {
    stack = [.item(item)]
  }

  /// Writes the texts before the next item, and gives the item.
  mutating func next() -> Item? {
    while let part = stack.popLast() {
      switch part {
      case .text(let text): self.text += text
      case .item(let item): return item
      }
    }
    return nil
  }

  mutating func write(_ text: String) {
    self.text += text
  }

  /// Adds parts to write before the rest.
  mutating func push(_ parts: [Part]) {
    stack += parts.reversed()
  }

  /// Adds groups of parts to write before the rest, with a separator
  /// between two groups.
  mutating func push(_ open: String, _ groups: [[Part]], separator: String, _ close: String) {
    stack.append(.text(close))
    for (index, group) in groups.enumerated().reversed() {
      stack += group.reversed()
      if index > 0 { stack.append(.text(separator)) }
    }
    stack.append(.text(open))
  }
}

/// The name as an HCL identifier, or in quotes if it is not one.
private func nameText(_ name: String) -> String {
  let scalars = name.unicodeScalars
  let isIdentifier =
    scalars.first?.properties.isIDStart == true
    && scalars.allSatisfy { $0 == "-" || $0.properties.isIDContinue }
  return isIdentifier ? name : quoteString(name)
}

extension CtyType: CustomStringConvertible, CustomDebugStringConvertible {
  /// The type in the form of an HCL type expression, such as
  /// `list(string)` or `object({port = number})`. A capsule type prints as
  /// its name.
  public var description: String { expressionText(separator: ", ", assignment: " = ") }

  /// The ``description``, with the name of the Swift type.
  public var debugDescription: String { "CtyType(\(description))" }

  /// The type as a type expression, with the separator between two
  /// attributes or elements, and the assignment between the name and the
  /// type of an attribute.
  package func expressionText(
    separator: String, assignment: String, marksOptionalAttributes: Bool = true
  ) -> String {
    var writer = TextWriter(self)
    while let type = writer.next() {
      switch type.kind {
      case .string: writer.write("string")
      case .bool: writer.write("bool")
      case .number: writer.write("number")
      case .dynamic: writer.write("any")
      case .list(let element): writer.push([.text("list("), .item(element), .text(")")])
      case .set(let element): writer.push([.text("set("), .item(element), .text(")")])
      case .map(let element): writer.push([.text("map("), .item(element), .text(")")])
      case .tuple(let elements):
        writer.push("tuple([", elements.map { [.item($0)] }, separator: separator, "])")
      case .object(let object):
        let optional = marksOptionalAttributes ? object.optionalAttributes : []
        writer.push(
          "object({",
          object.sortedAttributes.map { name, type in
            optional.contains(name)
              ? [.text(nameText(name) + assignment + "optional("), .item(type), .text(")")]
              : [.text(nameText(name) + assignment), .item(type)]
          },
          separator: separator, "})")
      case .capsule(let capsule): writer.write(capsule.name)
      }
    }
    return writer.text
  }
}

extension CtyValue: CustomStringConvertible, CustomDebugStringConvertible {
  /// The value as short text that reads like HCL, such as
  /// `{name = "web", port = 80}`.
  ///
  /// The text is for messages and logs, and it can change in a later
  /// version. A null value prints as `null(string)`, and an unknown value as
  /// `unknown(string)` with its refinements. The marks come after the value
  /// that has them. A capsule value prints as the
  /// ``CtyCapsule/Operations/describe`` of its type says.
  ///
  /// The text shows the content of a marked value. Do not print a value that
  /// has sensitive parts.
  public var description: String {
    var writer = TextWriter(self)
    while let value = writer.next() {
      value.write(to: &writer)
    }
    return writer.text
  }

  /// The ``description`` with the type of the value.
  public var debugDescription: String { "CtyValue(\(type): \(description))" }

  /// Writes one level of the value.
  private func write(to writer: inout TextWriter<CtyValue>) {
    if isMarked {
      let (value, marks) = unmarked()
      let names = marks.map { String(reflecting: $0.base) }.sorted()
      writer.push([.item(value), .text(" (marked \(names.joined(separator: ", ")))")])
      return
    }
    switch storage {
    case .null:
      writer.write("null(\(type))")
    case .unknown(let unknown):
      let refinements = unknown.refinement.map(\.descriptions) ?? []
      writer.write("unknown(\(([type.description] + refinements).joined(separator: ", ")))")
    case .bool(let bool):
      writer.write(bool ? "true" : "false")
    case .number:
      writer.write(decimalString)
    case .string(let string):
      writer.write(quoteString(string))
    case .capsule(let box):
      writer.write(
        type.capsuleOperations.describe?(box.value) ?? "\(type)(\(String(describing: box.value)))")
    default:
      switch type.kind {
      case .set:
        writer.push("set([", elements.map { [.item($0.value)] }, separator: ", ", "])")
      case .map:
        writer.push(
          "{", elements.map { [.text(quoteString($0.key.stringValue) + " = "), .item($0.value)] },
          separator: ", ", "}")
      case .object:
        writer.push(
          "{", elements.map { [.text(nameText($0.key.stringValue) + " = "), .item($0.value)] },
          separator: ", ", "}")
      default:
        writer.push("[", elements.map { [.item($0.value)] }, separator: ", ", "]")
      }
    }
  }
}

extension Refinement {
  /// Each refinement as short text, such as `not null`.
  fileprivate var descriptions: [String] {
    var result: [String] = []
    switch isNull {
    case .false: result.append("not null")
    case .true: result.append("null")
    case .unknown: break
    }
    switch kind {
    case .nullable:
      break
    case .string(let prefix):
      if !prefix.isEmpty { result.append("prefix \(quoteString(prefix))") }
    case .number(let bounds):
      if let min = bounds.min, !min.isIdentical(to: .negativeInfinity) {
        result.append("\(bounds.minInclusive ? ">=" : ">") \(min)")
      }
      if let max = bounds.max, !max.isIdentical(to: .positiveInfinity) {
        result.append("\(bounds.maxInclusive ? "<=" : "<") \(max)")
      }
    case .collection(let minLength, let maxLength):
      if minLength != 0 { result.append("length >= \(minLength)") }
      if maxLength != Int.max { result.append("length <= \(maxLength)") }
    }
    return result
  }
}

extension CtyPath: CustomStringConvertible, CustomDebugStringConvertible {
  /// The steps of the path as HCL writes them, such as `.servers[0]["a"]`.
  /// The empty path prints as an empty string.
  public var description: String { steps.map(\.description).joined() }

  /// The ``description``, with the name of the Swift type.
  public var debugDescription: String { "CtyPath(\(description))" }
}

extension CtyPathStep: CustomStringConvertible {
  /// The step as HCL writes it: `.name` or `[key]`. The step `[*]` stands
  /// for any key.
  public var description: String {
    switch self {
    case .index(let key) where !key.isKnown: "[*]"
    case .index(let key): "[\(key)]"
    case .attribute(let name): ".\(nameText(name))"
    }
  }
}
