extension HCLJSON.Body {
  /// The path to the innermost object or array that holds the offset,
  /// such as `resource.null_resource.boz`, or `nil` if there is none.
  func contextDescription(at offset: Int) -> String? {
    var steps: [String] = []
    var node = value
    search: while true {
      switch node {
      case .object(let object):
        // A property whose object or array holds the offset.
        for attribute in object.attributes {
          let value = tree.nodes[attribute.value]
          guard value.isContainer, value.range.contains(offset: offset) else { continue }
          steps.append("." + attribute.name)
          node = value
          continue search
        }
      case .array(let array):
        // An element that is an object or array and holds the offset.
        for (index, element) in array.values.enumerated() {
          let value = tree.nodes[element]
          guard value.isContainer, value.range.contains(offset: offset) else { continue }
          steps.append("[\(index)]")
          node = value
          continue search
        }
      default:
        break
      }
      break
    }
    var result = steps.joined()
    if result.hasPrefix(".") {
      result.removeFirst()
    }
    return result.isEmpty ? nil : result
  }
}

extension HCLJSON.Node {
  fileprivate var isContainer: Bool {
    switch self {
    case .object, .array: true
    default: false
    }
  }
}
