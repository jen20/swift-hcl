// Internal declarations used: HCLWrite.NodeCell, Node.walkChildNodes and
// the leaf content classes, because the expected trees show the internal
// nodes and their type names.
@testable import HCLWrite

/// The tree under the node as text, one node a line, indented two spaces a
/// level: the node type name, then the value in quotes if it is not empty.
/// The value escapes `\`, `"`, newlines and tabs.
func dumpTree(_ node: HCLWrite.NodeCell) -> String {
  var lines: [String] = []
  dump(node.content, depth: 0, into: &lines)
  return lines.joined(separator: "\n")
}

/// The tree of an expression, wrapped in a node.
func dumpTree(_ expression: HCLWrite.Expression) -> String {
  dumpTree(HCLWrite.NodeCell(expression))
}

private func nodeTypeName(_ content: HCLWrite.Node) -> String {
  switch content {
  case is HCLWrite.TokenList: "Tokens"
  case is HCLWrite.Comments: "comments"
  case is HCLWrite.Identifier: "identifier"
  case is HCLWrite.Number: "number"
  case is HCLWrite.Quoted: "quoted"
  case is HCLWrite.BlockLabels: "blockLabels"
  default: String(describing: type(of: content))
  }
}

private func dump(_ content: HCLWrite.Node, depth: Int, into lines: inout [String]) {
  let index = lines.count
  lines.append(String(repeating: "  ", count: depth) + nodeTypeName(content))
  var value = ""
  var hasChildren = false
  if let tokens = content as? HCLWrite.TokenList {
    value = String(decoding: tokens.tokens.bytes, as: UTF8.self)
  } else {
    content.walkChildNodes { child in
      hasChildren = true
      dump(child.content, depth: depth + 1, into: &lines)
    }
    if !hasChildren {
      value = String(decoding: content.tokens.bytes, as: UTF8.self)
    }
  }
  if !value.isEmpty {
    let escaped = value.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"")
      .replacing("\n", with: "\\n").replacing("\t", with: "\\t")
    lines[index] += " \"\(escaped)\""
  }
}
