import Cty
import HCL

extension HCLWrite {
  /// An expression. It knows the absolute traversals in it, and it can wrap
  /// a construct that it knows more about, such as an object constructor.
  public final class Expression: Node, UnwrapNode {
    var absoluteTraversals = NodeSet()
    var wrapped: NodeCell?

    override init() {}

    /// An expression with the tokens as they are.
    ///
    /// The tokens are not checked: the caller must make sure that they are
    /// a valid expression. Prefer ``init(literal:)`` or
    /// ``init(_:)``.
    ///
    /// The tokens are not read, so ``variables`` is empty, even if the
    /// tokens have a traversal.
    public convenience init(rawTokens tokens: TokenSequence) {
      self.init()
      children.appendUnstructuredTokens(tokens)
    }

    /// An expression with the constant value.
    ///
    /// Native syntax has no list, map or set literal. These values become
    /// tuple and object constructors, so a reader needs the type to get the
    /// same value back.
    ///
    /// - Throws: A `CtyPathError` if source code cannot represent the value.
    ///   See ``TokenSequence/init(literal:)``.
    public convenience init(literal value: CtyValue) throws(CtyPathError) {
      self.init(rawTokens: try TokenSequence(literal: value))
    }

    /// An expression from a traversal.
    ///
    /// - Precondition: The traversal is not a pattern, and each index is a
    ///   known string or number.
    public convenience init(_ traversal: HCLTraversal) {
      precondition(!traversal.isPattern, "a traversal pattern is not an expression")
      let physical = Traversal()
      do {
        let name = TraversalNameStep()
        name.nameNode = name.children.append(
          Identifier(Token(type: .identifier, bytes: Array(traversal.rootName.utf8))))
        physical.steps.add(physical.children.append(name))
      }
      for step in traversal.path {
        switch step {
        case .attribute(let attributeName, _):
          let name = TraversalNameStep()
          name.children.appendUnstructuredTokens([Token(type: .dot, bytes: [UInt8(ascii: ".")])])
          name.nameNode = name.children.append(
            Identifier(Token(type: .identifier, bytes: Array(attributeName.utf8))))
          physical.steps.add(physical.children.append(name))
        case .index(let key, _):
          let index = TraversalIndexStep()
          index.children.appendUnstructuredTokens([
            Token(type: .openBracket, bytes: [UInt8(ascii: "[")])
          ])
          index.keyNode = index.children.append(
            Expression(rawTokens: HCLWrite.indexKeyTokens(key)))
          index.children.appendUnstructuredTokens([
            Token(type: .closeBracket, bytes: [UInt8(ascii: "]")])
          ])
          physical.steps.add(physical.children.append(index))
        case .splat:
          break  // The precondition excludes it.
        }
      }
      self.init()
      absoluteTraversals.add(children.append(physical))
    }

    func unwrap() -> NodeCell? {
      wrapped
    }

    /// Makes the content the wrapped construct of the expression. Stops the
    /// program if the expression already wraps one.
    func wrap(_ content: Node) {
      if wrapped != nil {
        preconditionFailure("the expression already wraps a construct")
      }
      let node = NodeCell(content)
      wrapped = node
      children.appendNode(node)
    }

    /// The absolute traversals in the expression, in source order.
    public var variables: [Traversal] {
      // The stack holds the expressions of the wrapped constructs still to
      // visit, the next one last.
      var result: [Traversal] = []
      var stack: [Expression] = [self]
      while let expression = stack.popLast() {
        if let source = expression.unwrap()?.content as? VariableSource {
          stack.append(contentsOf: source.variableExpressions().reversed())
        } else {
          result.append(
            contentsOf: expression.absoluteTraversals.list().map {
              $0.content(as: Traversal.self)
            })
        }
      }
      return result
    }

    /// Replaces a prefix of the absolute traversals in the expression in
    /// place. A traversal that starts with the attribute names in `prefix`
    /// gets the names in `replacement` instead. A caller can rename a
    /// symbol in each expression of its input this way.
    ///
    /// The two arrays must have the same length, or the program stops. Only
    /// names match. An index step never matches.
    public func renameVariablePrefix(_ prefix: [String], to replacement: [String]) {
      precondition(
        prefix.count == replacement.count,
        "the prefix and its replacement must have the same number of names")
      traversals: for traversal in variables {
        if traversal.steps.count < prefix.count {
          continue
        }
        let stepNodes = traversal.steps.list()
        for (index, name) in prefix.enumerated() {
          guard let step = stepNodes[index].content as? TraversalNameStep else {
            continue traversals
          }
          let found = step.nameNode!.content(as: Identifier.self).token.bytes
          if !found.elementsEqual(name.utf8) {
            continue traversals
          }
        }

        for (index, name) in replacement.enumerated() {
          let step = stepNodes[index].content(as: TraversalNameStep.self)
          step.nameNode!.content(as: Identifier.self).token.bytes = Array(name.utf8)
        }
      }
    }

    /// What an expression is, with the node of a construct that a caller can
    /// read further.
    public enum Kind {
      /// A call of a function.
      case functionCall(FunctionCallExpression)

      /// An object constructor.
      case object(ObjectConstructorExpression)

      /// A tuple constructor.
      case tuple(TupleConstructorExpression)

      /// A quoted string with no template sequence, and its value.
      case string(String)

      /// Any other expression.
      case other
    }

    /// What the expression is.
    ///
    /// A new expression from tokens is ``Kind/other``, because nothing
    /// reads the tokens.
    public var kind: Kind {
      switch wrapped?.content {
      case let call as FunctionCallExpression: return .functionCall(call)
      case let object as ObjectConstructorExpression: return .object(object)
      case let tuple as TupleConstructorExpression: return .tuple(tuple)
      case let quoted as Quoted: return quoted.value.map { .string($0) } ?? .other
      default: return .other
      }
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      absoluteTraversals.takeChildren(into: &stack)
      if let wrapped {
        stack.append(wrapped)
        self.wrapped = nil
      }
    }
  }

  /// A construct that has expressions with variables of their own, such as
  /// the arguments of a function call.
  protocol VariableSource {
    /// The expressions whose variables are the variables of the construct,
    /// in order.
    func variableExpressions() -> [Expression]
  }

  /// A sequence of variable, attribute and index operations.
  public final class Traversal: Node {
    var steps = NodeSet()

    override init() {}

    /// The name of the variable at the root.
    public var rootName: String {
      let root = steps.list()[0].content(as: TraversalNameStep.self)
      return root.nameNode!.content(as: Identifier.self).name
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      steps.takeChildren(into: &stack)
    }
  }

  /// A step of a traversal that is a name: the root name or an attribute.
  final class TraversalNameStep: Node {
    var nameNode: NodeCell?

    override init() {}

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let nameNode {
        stack.append(nameNode)
        self.nameNode = nil
      }
    }
  }

  /// A step of a traversal that is an index.
  final class TraversalIndexStep: Node {
    var keyNode: NodeCell?

    override init() {}

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let keyNode {
        stack.append(keyNode)
        self.keyNode = nil
      }
    }
  }
}
