// A type contains itself if its fields lead back to it, through block,
// and body fields. The Swift runtime releases a nested array or
// optional with one function call for each level, so the release of a
// deep value of such a type can overflow the stack. A cycle that goes
// through an `HCLBlockList` field releases its values without recursion
// at that field, so the stack stays bounded at any depth.

extension HCLTyped {
  /// Whether the type can contain itself through a cycle of fields with
  /// no ``HCLBlockList`` field, so that the release of a deep value
  /// recurses to the depth of the value.
  ///
  /// - Precondition: The field lists of the types are valid.
  static func containsItselfRecursively<T: HCLDecodable>(_ type: T.Type) -> Bool {
    do {
      return try fieldModel(for: type).containsItselfRecursively()
    } catch {
      preconditionFailure(error.description)
    }
  }

  /// Whether the type of the model can contain itself through a cycle of
  /// fields with no ``HCLBlockList`` field. It reads the models of the
  /// types that the type can contain.
  static func containsItselfRecursively(
    _ model: any AnyFieldModel
  ) throws(FieldListError) -> Bool {
    // The types that the type can contain, and for each type the types
    // that it holds through fields whose release recurses.
    var recursiveEdges: [ObjectIdentifier: [ObjectIdentifier]] = [:]
    var seen: Set<ObjectIdentifier> = [ObjectIdentifier(model)]
    var pending: [(id: ObjectIdentifier, model: any AnyFieldModel)] = [
      (ObjectIdentifier(model), model)
    ]
    while let next = pending.popLast() {
      var edges: [ObjectIdentifier] = []
      for nested in next.model.nestedTypes {
        let nestedModel = try anyFieldModel(for: nested.type)
        let id = ObjectIdentifier(nestedModel)
        if !nested.releasesIteratively {
          edges.append(id)
        }
        if seen.insert(id).inserted {
          pending.append((id, nestedModel))
        }
      }
      recursiveEdges[next.id] = edges
    }
    return hasCycle(recursiveEdges)
  }

  /// Whether the graph has a cycle. It removes each node that no edge
  /// reaches, until none is left. The nodes that are left are on a cycle
  /// or reached from one.
  private static func hasCycle(_ edges: [ObjectIdentifier: [ObjectIdentifier]]) -> Bool {
    var incoming: [ObjectIdentifier: Int] = [:]
    for (node, targets) in edges {
      if incoming[node] == nil {
        incoming[node] = 0
      }
      for target in targets {
        incoming[target, default: 0] += 1
      }
    }
    var free = incoming.compactMap { $0.value == 0 ? $0.key : nil }
    var removed = 0
    while let node = free.popLast() {
      removed += 1
      for target in edges[node] ?? [] {
        incoming[target]! -= 1
        if incoming[target] == 0 {
          free.append(target)
        }
      }
    }
    return removed < incoming.count
  }
}
