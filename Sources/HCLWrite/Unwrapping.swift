extension HCLWrite {
  /// A content that wraps the node of another content.
  protocol UnwrapNode {
    func unwrap() -> NodeCell?
  }

  /// The first node from `node` down its chain of wrapped nodes whose
  /// content is a `Content`, or nil if there is none.
  static func unwrap<Content: Node>(_ node: NodeCell?, until: Content.Type) -> NodeCell? {
    var node = node
    while let current = node {
      if current.content is Content {
        return current
      }
      guard let wrapper = current.content as? UnwrapNode else {
        return nil
      }
      node = wrapper.unwrap()
    }
    return nil
  }
}
