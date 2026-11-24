// The tests of the JSON syntax compare parse trees and body content as a
// text dump of each, in the format of the program that made the expected
// dumps from Go HCL.

import Cty

// Internal declarations used: HCLJSON.Node, HCLJSON.Body and
// HCLJSON.Expression, to dump the parse tree.
@testable import HCL

/// A text dump of a JSON parse tree.
func dumpJSONNode(_ node: HCLJSON.Node, in tree: HCLJSON.Tree) -> String {
  let dumper = JSONDumper()
  dumper.node(node, tree)
  return dumper.text
}

/// A text dump of body content from a JSON body.
func dumpJSONContent(_ content: HCLBodyContent) -> String {
  let dumper = JSONDumper()
  dumper.content(content)
  return dumper.text
}

/// A text dump of attributes from a JSON body, sorted by name.
func dumpJSONAttributes(_ attributes: [String: HCLAttribute]) -> String {
  let dumper = JSONDumper()
  dumper.attributes(attributes)
  return dumper.text
}

/// A text dump of diagnostics, with every field but the expression and the
/// evaluation context.
func dumpJSONDiagnostics(_ diagnostics: HCLDiagnostics) -> String {
  let dumper = JSONDumper()
  for diagnostic in diagnostics {
    let severity =
      switch diagnostic.severity {
      case .error: "error"
      case .warning: "warning"
      }
    dumper.line("Diagnostic \(severity) \(diagnostic.summary)")
    dumper.nested {
      dumper.line("Detail \(diagnostic.detail)")
      dumper.line("Subject \(r(diagnostic.subject))")
      dumper.line("Context \(r(diagnostic.context))")
    }
  }
  return dumper.text
}

private func r(_ range: HCLRange) -> String {
  "\(range.filename):\(range.start.line),\(range.start.column),\(range.start.byte)-\(range.end.line),\(range.end.column),\(range.end.byte)"
}

private func r(_ range: HCLRange?) -> String {
  range.map { r($0) } ?? "nil"
}

private final class JSONDumper {
  private var lines: [String] = []
  private var indent = ""

  /// The lines, without a newline after the last one, as a multi-line
  /// string literal gives them.
  var text: String { lines.joined(separator: "\n") }

  func line(_ line: String) {
    lines.append(indent + line)
  }

  func nested(_ body: () -> Void) {
    let saved = indent
    indent += "  "
    body()
    indent = saved
  }

  func node(_ node: HCLJSON.Node, _ tree: HCLJSON.Tree) {
    switch node {
    case .object(let object):
      line("Object \(r(object.range)) open=\(r(object.openRange)) close=\(r(object.closeRange))")
      nested {
        for attribute in object.attributes {
          line("Attr \(quoteString(attribute.name)) \(r(attribute.nameRange))")
          nested { self.node(tree.nodes[attribute.value], tree) }
        }
      }
    case .array(let array):
      line("Array \(r(array.range)) open=\(r(array.openRange))")
      nested {
        for value in array.values {
          self.node(tree.nodes[value], tree)
        }
      }
    case .boolean(let value, let range):
      line("Bool \(value) \(r(range))")
    case .number(let value, let range):
      line("Number \(value.numberText(.general)) \(r(range))")
    case .string(let value, let range):
      line("String \(quoteString(value)) \(r(range))")
    case .null(let range):
      line("Null \(r(range))")
    case .invalid(let range):
      line("Invalid \(r(range))")
    }
  }

  func attributes(_ attributes: [String: HCLAttribute]) {
    line("Attributes")
    nested {
      for name in attributes.keys.sorted() {
        let attribute = attributes[name]!
        line("Attribute \(name) name=\(attribute.name)")
        nested {
          line("Range \(r(attribute.range))")
          line("NameRange \(r(attribute.nameRange))")
          if let expression = attribute.expression as? HCLJSON.Expression {
            line("Expression")
            nested { self.node(expression.source, expression.tree) }
          } else {
            line("foreign expression \(type(of: attribute.expression))")
          }
        }
      }
    }
  }

  func content(_ content: HCLBodyContent) {
    attributes(content.attributes)
    line("Blocks")
    nested {
      for block in content.blocks {
        line("Block \(block.type) [\(block.labels.map(quoteString).joined(separator: " "))]")
        nested {
          line("DefRange \(r(block.definitionRange))")
          line("TypeRange \(r(block.typeRange))")
          line("LabelRanges [\(block.labelRanges.map(r).joined(separator: ", "))]")
          if let body = block.body as? HCLJSON.Body {
            line("Body hidden=[\(body.hiddenAttributes.sorted().joined(separator: " "))]")
            nested { self.node(body.value, body.tree) }
          } else {
            line("foreign body \(type(of: block.body))")
          }
        }
      }
    }
    line("MissingItemRange \(r(content.missingItemRange))")
  }
}
