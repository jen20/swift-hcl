// The tests compare syntax trees as a text dump of each tree, which also
// shows the difference when a test fails. Each node type needs a case in
// `TreeDumper.node(_:)`.

import Cty
import HCL
import TestSupport

/// A text dump of a syntax tree, with each field on its own line.
func dumpTree(_ node: any HCLSyntax.Node) -> String {
  let dumper = TreeDumper()
  dumper.node(node)
  return dumper.text
}

/// A text dump of body content: its attributes by name, its blocks in
/// order and its missing item range.
func dumpContent(_ content: HCLBodyContent) -> String {
  let dumper = TreeDumper()
  dumper.attributes(content.attributes)
  dumper.line("Blocks")
  dumper.nested {
    for block in content.blocks {
      dumper.line("HCLBlock \(block.type) \(block.labels)")
      dumper.nested {
        dumper.line("DefRange \(r(block.definitionRange))")
        dumper.line("TypeRange \(r(block.typeRange))")
        dumper.line("LabelRanges \(block.labelRanges.map(r))")
        dumper.anyBody(block.body)
      }
    }
  }
  dumper.line("MissingItemRange \(r(content.missingItemRange))")
  return dumper.text
}

/// A text dump of attributes, sorted by name.
func dumpAttributes(_ attributes: [String: HCLAttribute]) -> String {
  let dumper = TreeDumper()
  dumper.attributes(attributes)
  return dumper.text
}

/// A text dump of diagnostics, with every field but the expression and the
/// evaluation context.
func dumpDiagnostics(_ diagnostics: HCLDiagnostics) -> String {
  let dumper = TreeDumper()
  dumper.diagnostics(diagnostics)
  return dumper.text
}

private func r(_ range: HCLRange) -> String {
  "\(range.filename):\(range.start.line),\(range.start.column),\(range.start.byte)-\(range.end.line),\(range.end.column),\(range.end.byte)"
}

private func r(_ range: HCLRange?) -> String {
  range.map { r($0) } ?? "nil"
}

private final class TreeDumper {
  var text = ""
  var indent = ""

  func line(_ line: String) {
    text += indent + line + "\n"
  }

  func nested(_ body: () -> Void) {
    let saved = indent
    indent += "  "
    body()
    indent = saved
  }

  func attributes(_ attributes: [String: HCLAttribute]) {
    line("Attributes")
    nested {
      for name in attributes.keys.sorted() {
        let attribute = attributes[name]!
        line("HCLAttribute \(name) name=\(attribute.name)")
        nested {
          line("Range \(r(attribute.range))")
          line("NameRange \(r(attribute.nameRange))")
          expression(attribute.expression)
        }
      }
    }
  }

  func anyBody(_ body: any HCLBody) {
    if let body = body as? HCLSyntax.Body {
      node(body)
    } else {
      line("foreign body \(type(of: body))")
    }
  }

  func expression(_ expression: any HCLExpression) {
    if let expression = expression as? any HCLSyntax.Node {
      node(expression)
    } else {
      line("foreign expression \(type(of: expression))")
    }
  }

  func traversal(_ traversal: HCLTraversal) {
    line("Traversal")
    nested {
      line("Root \(traversal.rootName) \(r(traversal.rootRange))")
      path(traversal.path)
    }
  }

  func relativeTraversal(_ traversal: HCLRelativeTraversal) {
    line("Traversal")
    nested { path(traversal) }
  }

  private func path(_ steps: HCLRelativeTraversal) {
    for step in steps {
      switch step {
      case .attribute(let name, let range): line("Attr \(name) \(r(range))")
      case .index(let key, let range): line("Index \(goText(key)) \(r(range))")
      case .splat(let range): line("Splat \(r(range))")
      }
    }
  }

  func diagnostics(_ diagnostics: HCLDiagnostics) {
    for diagnostic in diagnostics {
      line("Diagnostic \(diagnostic.severity) \(diagnostic.summary)")
      nested {
        line("Detail \(diagnostic.detail)")
        line("Subject \(r(diagnostic.subject))")
        line("Context \(r(diagnostic.context))")
      }
    }
  }

  func node(_ node: any HCLSyntax.Node) {
    switch node {
    case let body as HCLSyntax.Body:
      line("Body")
      nested {
        line("Range \(r(body.range))")
        line("EndRange \(r(body.endRange))")
        line("Attributes")
        nested {
          for name in body.attributes.keys.sorted() {
            line("key \(name)")
            nested { self.node(body.attributes[name]!) }
          }
        }
        line("Blocks")
        nested {
          for block in body.blocks {
            self.node(block)
          }
        }
      }
    case let attribute as HCLSyntax.Attribute:
      line("Attribute \(attribute.name)")
      nested {
        line("Range \(r(attribute.range))")
        line("NameRange \(r(attribute.nameRange))")
        line("EqualsRange \(r(attribute.equalsRange))")
        self.node(attribute.expression)
      }
    case let block as HCLSyntax.Block:
      line("Block \(block.type) \(block.labels)")
      nested {
        line("TypeRange \(r(block.typeRange))")
        line("LabelRanges \(block.labelRanges.map(r))")
        line("OpenBraceRange \(r(block.openBraceRange))")
        line("CloseBraceRange \(r(block.closeBraceRange))")
        self.node(block.body)
      }
    case let literal as HCLSyntax.LiteralValueExpression:
      line("LiteralValueExpression \(goText(literal.value)) \(r(literal.range))")
    case let scope as HCLSyntax.ScopeTraversalExpression:
      line("ScopeTraversalExpression \(r(scope.range))")
      nested { traversal(scope.traversal) }
    case let relative as HCLSyntax.RelativeTraversalExpression:
      line("RelativeTraversalExpression \(r(relative.range))")
      nested {
        relativeTraversal(relative.traversal)
        self.node(relative.source)
      }
    case let parentheses as HCLSyntax.ParenthesizedExpression:
      line("ParenthesizedExpression \(r(parentheses.range))")
      nested { self.node(parentheses.expression) }
    case let binary as HCLSyntax.BinaryOperationExpression:
      line("BinaryOperationExpression \(binary.operator) \(r(binary.range))")
      nested {
        self.node(binary.lhs)
        self.node(binary.rhs)
      }
    case let unary as HCLSyntax.UnaryOperationExpression:
      line(
        "UnaryOperationExpression \(unary.operator) \(r(unary.range)) symbol \(r(unary.symbolRange))"
      )
      nested { self.node(unary.operand) }
    case let conditional as HCLSyntax.ConditionalExpression:
      line("ConditionalExpression \(r(conditional.range))")
      nested {
        self.node(conditional.condition)
        self.node(conditional.trueResult)
        self.node(conditional.falseResult)
      }
    case let call as HCLSyntax.FunctionCallExpression:
      line("FunctionCallExpression \(call.name) expandFinal=\(call.expandsLastArgument)")
      nested {
        line("NameRange \(r(call.nameRange))")
        line("OpenParenRange \(r(call.openParenRange))")
        line("CloseParenRange \(r(call.closeParenRange))")
        for argument in call.arguments {
          self.node(argument)
        }
      }
    case let index as HCLSyntax.IndexExpression:
      line(
        "IndexExpression \(r(index.range)) open \(r(index.openRange)) brackets \(r(index.bracketRange))"
      )
      nested {
        self.node(index.collection)
        self.node(index.key)
      }
    case let tuple as HCLSyntax.TupleConstructorExpression:
      line("TupleConstructorExpression \(r(tuple.range)) open \(r(tuple.openRange))")
      nested {
        for expression in tuple.expressions {
          self.node(expression)
        }
      }
    case let object as HCLSyntax.ObjectConstructorExpression:
      line("ObjectConstructorExpression \(r(object.range)) open \(r(object.openRange))")
      nested {
        for item in object.items {
          line("Item")
          nested {
            self.node(item.keyExpression)
            self.node(item.valueExpression)
          }
        }
      }
    case let key as HCLSyntax.ObjectConstructorKeyExpression:
      line("ObjectConstructorKeyExpression forceNonLiteral=\(key.isParenthesized)")
      nested { self.node(key.wrapped) }
    case let forExpression as HCLSyntax.ForExpression:
      line(
        "ForExpression key=\(forExpression.keyVariable ?? "nil") value=\(forExpression.valueVariable) group=\(forExpression.groupsValuesByKey) \(r(forExpression.range))"
      )
      nested {
        line("OpenRange \(r(forExpression.openRange))")
        line("CloseRange \(r(forExpression.closeRange))")
        line("Collection")
        nested { self.node(forExpression.collectionExpression) }
        line("Key")
        nested { forExpression.keyExpression.map { self.node($0) } }
        line("Value")
        nested { self.node(forExpression.valueExpression) }
        line("Condition")
        nested { forExpression.conditionExpression.map { self.node($0) } }
      }
    case let splat as HCLSyntax.SplatExpression:
      line(
        "SplatExpression attributeOnly=\(splat.isAttributeOnly) \(r(splat.range)) marker \(r(splat.markerRange))"
      )
      nested {
        line("Source")
        nested { self.node(splat.source) }
        line("Each")
        nested { self.node(splat.each) }
        line("Item")
        nested { self.node(splat.item) }
      }
    case let template as HCLSyntax.TemplateExpression:
      line("TemplateExpression \(r(template.range))")
      nested {
        for part in template.parts {
          self.node(part)
        }
      }
    case let wrap as HCLSyntax.InterpolationExpression:
      line("InterpolationExpression \(r(wrap.range))")
      nested { self.node(wrap.wrapped) }
    case let join as HCLSyntax.TemplateJoinExpression:
      line("TemplateJoinExpression")
      nested { self.node(join.tuple) }
    case let symbol as HCLSyntax.AnonymousSymbolExpression:
      line("AnonymousSymbolExpression \(r(symbol.range))")
    case let error as HCLSyntax.SyntaxErrorExpression:
      line("SyntaxErrorExpression \(goText(error.placeholder)) \(r(error.range))")
      nested { diagnostics(error.parseDiagnostics) }
    default:
      line("unknown node \(type(of: node))")
    }
  }
}
