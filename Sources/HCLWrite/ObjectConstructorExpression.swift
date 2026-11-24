import Cty
import HCL

extension HCLWrite {
  /// The content of an object constructor expression, such as
  /// `{ hat = "derby", (cat) = "calico" }`.
  public final class ObjectConstructorExpression: Node, VariableSource {
    var itemNodes = NodeSet()

    override init() {}

    /// The items of the object constructor, in order.
    public var items: [ObjectConstructorItem] {
      itemNodes.list().map { $0.content(as: ObjectConstructorItem.self) }
    }

    /// The item whose key is `key`, or nil if there is none.
    ///
    /// Only an item whose key is a name or a quoted string literal can
    /// match. The two forms are the same. An item whose key comes from a
    /// variable or another expression never matches.
    ///
    /// In `{ hat = "derby", "bat" = "cricket", (cat) = "calico" }`,
    /// `item(for: "hat")` and `item(for: "bat")` find their items, but no
    /// key finds the cat.
    public func item(for key: String) -> ObjectConstructorItem? {
      for node in itemNodes.list() {
        if let item = node.content as? ObjectConstructorItem, item.key.hasName(key) {
          return item
        }
      }
      return nil
    }

    /// The value of the item whose key is `key`, or nil if there is none.
    /// The keys match as in ``item(for:)``.
    public func value(for key: String) -> Expression? {
      item(for: key)?.value
    }

    func variableExpressions() -> [Expression] {
      var result: [Expression] = []
      for node in itemNodes.list() {
        guard let item = node.content as? ObjectConstructorItem else { continue }
        let key = item.keyNode!.content(as: ObjectConstructorKeyExpression.self)
        if let expression = key.wrapped?.content as? Expression {
          result.append(expression)
        }
        result.append(item.valueNode!.content(as: ObjectConstructorValue.self).expression)
      }
      return result
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      itemNodes.takeChildren(into: &stack)
    }
  }

  /// One item of an object constructor expression: a key and a value.
  public final class ObjectConstructorItem: Node {
    var keyNode: NodeCell?
    var valueNode: NodeCell?

    override init() {}

    /// The key of the item.
    public var key: ObjectConstructorKeyExpression {
      keyNode!.content(as: ObjectConstructorKeyExpression.self)
    }

    /// The expression of the value of the item.
    public var value: Expression { valueContent.expression }

    var valueContent: ObjectConstructorValue {
      valueNode!.content(as: ObjectConstructorValue.self)
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      for node in [keyNode, valueNode] {
        if let node { stack.append(node) }
      }
      keyNode = nil
      valueNode = nil
    }
  }

  /// The key of an object constructor item. It wraps a name or an
  /// expression.
  public final class ObjectConstructorKeyExpression: Node, UnwrapNode {
    var wrapped: NodeCell?

    init(_ wrapped: NodeCell) {
      self.wrapped = wrapped
      super.init()
      children.appendNode(wrapped)
    }

    func unwrap() -> NodeCell? {
      wrapped
    }

    /// The key, if it is an identifier or a quoted string literal. It is
    /// `nil` for any other expression.
    public var name: String? {
      if let node = HCLWrite.unwrap(wrapped, until: Identifier.self) {
        return node.content(as: Identifier.self).name
      }
      if let node = HCLWrite.unwrap(wrapped, until: Quoted.self) {
        return node.content(as: Quoted.self).value
      }
      return nil
    }

    func hasName(_ name: String) -> Bool { self.name == name }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let wrapped {
        stack.append(wrapped)
        self.wrapped = nil
      }
    }
  }

  /// The expression of an object constructor item.
  final class ObjectConstructorValue: Node {
    var expressionNode: NodeCell?

    override init() {}

    /// The expression of the value.
    var expression: Expression {
      expressionNode!.content(as: Expression.self)
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let expressionNode {
        stack.append(expressionNode)
        self.expressionNode = nil
      }
    }
  }
}
