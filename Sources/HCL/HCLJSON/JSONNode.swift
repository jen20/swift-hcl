import Cty

extension HCLJSON {
  /// The nodes of one parse.
  struct Tree: Sendable {
    let nodes: [Node]

    init(_ nodes: [Node]) {
      self.nodes = nodes
    }
  }

  /// A node of a JSON parse tree. A container refers to its children by
  /// their index in the ``Tree``.
  enum Node: Sendable {
    case object(ObjectValue)
    case array(ArrayValue)
    case boolean(Bool, range: HCLRange)
    case number(CtyValue, range: HCLRange)
    case string(String, range: HCLRange)
    case null(range: HCLRange)
    /// A placeholder where the input was too invalid for a value.
    case invalid(range: HCLRange)

    var range: HCLRange {
      switch self {
      case .object(let object): object.range
      case .array(let array): array.range
      case .boolean(_, let range), .number(_, let range), .string(_, let range), .null(let range),
        .invalid(let range):
        range
      }
    }

    var startRange: HCLRange {
      switch self {
      case .object(let object): object.openRange
      case .array(let array): array.openRange
      default: range
      }
    }
  }

  struct ObjectValue: Sendable {
    var attributes: [ObjectAttribute]
    /// The range from brace to brace.
    var range: HCLRange
    var openRange: HCLRange
    var closeRange: HCLRange
  }

  struct ObjectAttribute: Sendable {
    var name: String
    /// The index of the value in the tree.
    var value: Int
    var nameRange: HCLRange
  }

  struct ArrayValue: Sendable {
    /// The indexes of the elements in the tree.
    var values: [Int]
    /// The range from bracket to bracket.
    var range: HCLRange
    var openRange: HCLRange
  }
}
