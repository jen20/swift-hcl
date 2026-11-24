// Each node class keeps its children in a `ReleaseSlot`, so that the release
// of a deep tree does not recurse.

import Cty

extension HCLSyntax {
  /// A node of the syntax tree: a body, a block, an attribute or an
  /// expression.
  ///
  /// A node is a class. Its properties are read-only, so a tree can be
  /// shared between tasks. Only the types of this module can conform to the
  /// protocol.
  public protocol Node: AnyObject, Sendable {
    /// The source range of the node.
    var range: HCLRange { get }

    /// The child nodes, in order.
    var children: [any Node] { get }
  }
}
