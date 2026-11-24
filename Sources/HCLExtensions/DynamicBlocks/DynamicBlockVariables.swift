import Cty
import HCL

/// The variables of the body and of its nested blocks, depth first.
///
/// `describe` gives the schema of a body and the state for its nested blocks,
/// from the state of the body. The walk leaves out a body without a schema or
/// a state. The depth of the blocks comes from the input, so the walk uses a
/// stack on the heap.
func collectVariables<State>(
  of body: any HCLBody, scope: HCLDynamicBlockVariableScope, start: State,
  describe: (State, any HCLBody) -> (
    schema: HCLBodySchema, child: (_ blockType: String) -> State?
  )?
) -> [HCLTraversal] {
  let root = VariableWalkNode(body: body, scope: .empty, includeContent: scope == .all)
  var result: [HCLTraversal] = []
  var stack = [(root, start)]
  while let (node, state) = stack.popLast() {
    guard let (schema, childState) = describe(state, node.body) else { continue }
    let (variables, children) = node.visit(schema)
    result.append(contentsOf: variables)
    // Push in reverse, so that the first child comes off the stack first.
    for child in children.reversed() {
      if let state = childState(child.blockTypeName) {
        stack.append((child.node, state))
      }
    }
  }
  return result
}

/// A body in a walk of variables.
private struct VariableWalkNode {
  let body: any HCLBody
  let scope: IteratorScope
  let includeContent: Bool

  /// The variables that the `dynamic` blocks directly in the body need,
  /// and the child nodes that the walk must visit next.
  ///
  /// The caller uses the block type name of each child to find the
  /// schema for its content, and visits it with that schema.
  func visit(
    _ schema: HCLBodySchema
  ) -> (variables: [HCLTraversal], children: [VariableWalkChild]) {
    let extended = HCLBodySchema(
      attributes: schema.attributes, blocks: schema.blocks + [dynamicBlockHeaderSchema])
    let (partial, _) = body.partialContent(matching: extended).pair
    let container = partial.content

    var variables: [HCLTraversal] = []
    var children: [VariableWalkChild] = []

    if includeContent {
      // The attributes are in the order of the source, so that the order
      // is stable.
      for attribute in sortedBySource(container.attributes) {
        for traversal in attribute.expression.variables {
          if !scope.contains(traversal.rootName) {
            variables.append(traversal)
          }
        }
      }
    }

    for block in container.blocks {
      guard block.type == "dynamic" else {
        children.append(
          VariableWalkChild(
            blockTypeName: block.type,
            node: VariableWalkNode(
              body: block.body, scope: scope, includeContent: includeContent)))
        continue
      }

      let blockTypeName = block.labels[0]
      let (partial, _) = block.body.partialContent(matching: variableDetectionInnerSchema).pair
      let inner = partial.content

      var iteratorName = blockTypeName
      if let attribute = inner.attributes["iterator"] {
        // An invalid dynamic block is left out: its content gives an
        // error later anyway.
        guard let traversal = attribute.expression.staticTraversal else { continue }
        iteratorName = traversal.rootName
      }
      let blockScope = scope.adding(iteratorName, key: .dynamic, value: .dynamic)

      if let attribute = inner.attributes["for_each"] {
        // Leave out the iterators of the blocks around.
        for traversal in attribute.expression.variables where !scope.contains(traversal.rootName) {
          variables.append(traversal)
        }
      }
      if let attribute = inner.attributes["labels"] {
        // The label expressions have both the iterator of this block and
        // the iterators of the blocks around.
        for traversal in attribute.expression.variables {
          if !blockScope.contains(traversal.rootName) {
            variables.append(traversal)
          }
        }
      }

      // The schema asks only for content blocks. An expansion needs
      // exactly one, but here more are allowed, so that callers still
      // get the variables of a dynamic block with errors.
      for contentBlock in inner.blocks {
        children.append(
          VariableWalkChild(
            blockTypeName: blockTypeName,
            node: VariableWalkNode(
              body: contentBlock.body, scope: blockScope,
              includeContent: includeContent)))
      }
    }
    return (variables, children)
  }
}

/// A child node of a walk of variables.
private struct VariableWalkChild {
  /// The type name of the block of the child, which gives the schema for its
  /// content.
  let blockTypeName: String
  let node: VariableWalkNode
}

/// The attributes in the order of their source ranges, then their names.
private func sortedBySource(_ attributes: [String: HCLAttribute]) -> [HCLAttribute] {
  attributes.values.sorted {
    ($0.range.filename, $0.range.start.byte, $0.name)
      < ($1.range.filename, $1.range.start.byte, $1.name)
  }
}

/// A looser schema than those of the expansion, to find as many variables
/// as possible in blocks with errors.
private let variableDetectionInnerSchema = HCLBodySchema(
  attributes: [
    HCLAttributeSchema(name: "for_each", isRequired: false),
    HCLAttributeSchema(name: "labels", isRequired: false),
    HCLAttributeSchema(name: "iterator", isRequired: false),
  ],
  blocks: [HCLBlockHeaderSchema(type: "content")])
