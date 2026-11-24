// The nodes of the tree point both ways. The
// strong references go from a content to its child list, from a list to its
// first node, from a node to its content and from a node to the node after
// it. The references back (to the node before, to the last node, to the
// list, and to the parent) are weak, so the tree has no reference cycles.
//
// Each class here frees its children with an explicit stack.
// Otherwise the release of a long list or of a deep tree recurses on the
// system stack.

extension HCLWrite {
  /// A construct in the tree of a file, such as a body, an attribute or an
  /// expression.
  ///
  /// Each type of the tree is a subclass.
  public class Node: CustomStringConvertible {
    /// The node that holds this content in the tree, if any.
    weak var parent: NodeCell?

    /// The child nodes, in source order. A leaf has none.
    let children = NodeList()

    init() {}

    deinit { HCLWrite.releaseChildren(of: self) }

    /// The tokens of a leaf, or nil for a content with child nodes.
    var leafTokens: TokenSequence? { nil }

    /// Calls `body` for each direct child node, in order.
    final func walkChildNodes(_ body: (NodeCell) -> Void) {
      var node = children.first
      while let current = node {
        body(current)
        node = current.after
      }
    }

    /// The tokens of the node and of all its descendants, in source order.
    public final var tokens: TokenSequence {
      var result = TokenSequence()
      HCLWrite.appendTokens(of: self, to: &result)
      return result
    }

    /// The source of the node as text.
    public var description: String { tokens.description }

    /// Stops the program if this content is already in the tree.
    final func assertUnattached() {
      if let parent {
        preconditionFailure("this \(type(of: parent.content)) is already in a tree")
      }
    }

    /// Moves each strong reference to a child object onto `stack`, so that
    /// the caller can release them without recursion. A subclass with node
    /// fields or node sets moves them too.
    func takeChildren(into stack: inout [AnyObject]) {
      children.takeChildren(into: &stack)
    }
  }

  /// A node of the tree: an element of a list of nodes, with its content.
  ///
  /// It is a class because the tree is a linked list, and handles refer to
  /// nodes in place.
  final class NodeCell {
    private var storedContent: Node?

    /// A live node always has content. Release moves it onto the work stack.
    var content: Node { storedContent! }

    /// The content, as the type that the structure of the tree gives it.
    ///
    /// - Precondition: The content has that type.
    func content<Content: Node>(as type: Content.Type) -> Content {
      guard let content = content as? Content else {
        preconditionFailure("the syntax tree has a \(Swift.type(of: self.content)) for a \(type)")
      }
      return content
    }

    weak var list: NodeList?
    weak var before: NodeCell?
    var after: NodeCell?

    init(_ content: Node) {
      storedContent = content
    }

    deinit { HCLWrite.releaseChildren(of: self) }

    /// Removes the node from its list. A node that is not in a list stays
    /// as it is.
    func detach() {
      guard let list else { return }
      before?.after = after
      after?.before = before
      if list.first === self {
        list.first = after
      }
      if list.last === self {
        list.last = before
      }
      setList(nil)
      before = nil
      after = nil
    }

    /// Records the list that holds the node, and keeps the parent of its
    /// content in step.
    func setList(_ nodes: NodeList?) {
      list = nodes
      content.parent = nodes == nil ? nil : self
    }

    /// Removes the node from its list and puts a new node with `content` in
    /// its place. Stops the program if the node is not in a list.
    ///
    /// The list keeps all of its nodes, also when the node is the first or
    /// the last of the list.
    @discardableResult
    func replaceWith(_ content: Node) -> NodeCell {
      guard let list else {
        preconditionFailure("cannot replace a node that is not in a list")
      }
      let before = self.before
      let after = self.after
      self.before = nil
      self.after = nil
      setList(nil)

      let new = NodeCell(content)
      new.before = before
      new.after = after
      new.setList(list)
      before?.after = new
      after?.before = new
      if list.first === self {
        list.first = new
      }
      if list.last === self {
        list.last = new
      }
      return new
    }

    /// Stops the program if the node is in a list.
    func assertUnattached() {
      if list != nil {
        preconditionFailure("the node is already in a list")
      }
    }

    func takeChildren(into stack: inout [AnyObject]) {
      if let storedContent {
        stack.append(storedContent)
        self.storedContent = nil
      }
      if let after {
        stack.append(after)
        self.after = nil
      }
    }
  }

  /// A list of nodes.
  ///
  /// It is a class because a construct and its handles change one list in
  /// place.
  final class NodeList {
    var first: NodeCell?
    weak var last: NodeCell?

    deinit {
      var stack: [AnyObject] = []
      takeChildren(into: &stack)
      HCLWrite.release(&stack)
    }

    /// Removes every node from the list.
    func clear() {
      var node = first
      while let current = node {
        current.setList(nil)
        node = current.after
      }
      first = nil
      last = nil
    }

    /// Appends a new node with the content, and gives the node.
    @discardableResult
    func append(_ content: Node) -> NodeCell {
      let node = NodeCell(content)
      appendNode(node)
      return node
    }

    func appendNode(_ node: NodeCell) {
      if let last {
        node.before = last
        last.after = node
      }
      node.setList(self)
      last = node
      if first == nil {
        first = node
      }
    }

    /// Inserts a new node with the content before `position`, and gives the
    /// node.
    @discardableResult
    func insert(before position: NodeCell?, _ content: Node) -> NodeCell {
      let node = NodeCell(content)
      insertNode(before: position, node)
      return node
    }

    /// Inserts the node before `position`. With no position, the list must
    /// be empty, and the node becomes its only node.
    func insertNode(before position: NodeCell?, _ node: NodeCell) {
      if let position {
        position.before?.after = node
        node.before = position.before
        position.before = node
        node.after = position
        if first === position {
          first = node
        }
      } else {
        first = node
        last = node
      }
      node.setList(self)
    }

    /// Appends a node with the tokens, unless there are none. Gives the new
    /// node, or nil.
    @discardableResult
    func appendUnstructuredTokens(_ tokens: TokenSequence) -> NodeCell? {
      if tokens.isEmpty {
        return nil
      }
      return append(TokenList(tokens))
    }

    func takeChildren(into stack: inout [AnyObject]) {
      if let first {
        stack.append(first)
        self.first = nil
      }
    }
  }

  /// A set of nodes of one list, which have a role in common.
  struct NodeSet {
    private var nodes: [ObjectIdentifier: NodeCell] = [:]

    var count: Int { nodes.count }

    /// The nodes in no defined order.
    var unordered: Dictionary<ObjectIdentifier, NodeCell>.Values { nodes.values }

    func has(_ node: NodeCell) -> Bool {
      nodes[ObjectIdentifier(node)] != nil
    }

    mutating func add(_ node: NodeCell) {
      nodes[ObjectIdentifier(node)] = node
    }

    mutating func remove(_ node: NodeCell) {
      nodes[ObjectIdentifier(node)] = nil
    }

    mutating func clear() {
      nodes.removeAll()
    }

    /// The nodes in the order of their list.
    func list() -> [NodeCell] {
      guard let list = nodes.values.first(where: { $0.list != nil })?.list else {
        return []
      }
      var result: [NodeCell] = []
      result.reserveCapacity(nodes.count)
      var node = list.first
      while let current = node {
        if has(current) {
          result.append(current)
        }
        node = current.after
      }
      return result
    }

    mutating func takeChildren(into stack: inout [AnyObject]) {
      for node in nodes.values { stack.append(node) }
      nodes.removeAll()
    }
  }

  /// Appends the tokens of `content` and of all its descendants to `tokens`
  /// in order, with a stack on the heap.
  static func appendTokens(of content: Node, to tokens: inout TokenSequence) {
    if let leaf = content.leafTokens {
      tokens.append(contentsOf: leaf)
      return
    }
    // The stack holds the next node to visit at each level.
    var stack: [NodeCell] = []
    if let first = content.children.first {
      stack.append(first)
    }
    while let node = stack.popLast() {
      if let after = node.after {
        stack.append(after)
      }
      if let leaf = node.content.leafTokens {
        tokens.append(contentsOf: leaf)
      } else if let first = node.content.children.first {
        stack.append(first)
      }
    }
  }

  /// Releases the children of `object` with a stack on the heap.
  static func releaseChildren(of object: Node) {
    var stack: [AnyObject] = []
    object.takeChildren(into: &stack)
    release(&stack)
  }

  /// Releases the children of `node` with a stack on the heap.
  static func releaseChildren(of node: NodeCell) {
    var stack: [AnyObject] = []
    node.takeChildren(into: &stack)
    release(&stack)
  }

  /// Releases the objects on the stack. An object that nothing else holds
  /// gives its children to the stack first, so that no release recurses.
  ///
  /// The uniqueness check needs a variable of a class type. A check of an
  /// AnyObject variable does not find a unique reference, and the loop must
  /// not keep a second reference to the object that it checks.
  static func release(_ stack: inout [AnyObject]) {
    while !stack.isEmpty {
      if stack[stack.count - 1] is NodeCell {
        var node = stack.removeLast() as! NodeCell
        if isKnownUniquelyReferenced(&node) {
          node.takeChildren(into: &stack)
        }
      } else if stack[stack.count - 1] is Node {
        var content = stack.removeLast() as! Node
        if isKnownUniquelyReferenced(&content) {
          content.takeChildren(into: &stack)
        }
      } else {
        stack.removeLast()
      }
    }
  }
}
