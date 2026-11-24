extension CtyConvert {
  /// The preference order of two types for unification: negative if `a`
  /// is preferred, positive if `b` is, and zero if neither.
  ///
  /// The result is useful only for unification, because it assumes that
  /// the caller checks that each suggested conversion exists.
  static func compareTypes(_ a: CtyType, _ b: CtyType) -> Trampoline<Int> {
    .later {
      var a = a
      var b = b
      // The element types of two collections of the same kind decide, so
      // that comparison is a loop.
      while true {
        // The dynamic type is the least preferred, because anything
        // converts to it. Assume that dynamic types become the types of
        // their neighbors.
        if a == .dynamic || b == .dynamic {
          if a != .dynamic { return .value(-1) }
          if b != .dynamic { return .value(1) }
          return .value(0)
        }

        switch (a.kind, b.kind) {
        case (.string, .string): return .value(0)
        // String is a supertype of all of the primitive types, because a
        // string can represent each primitive value.
        case (.string, .bool), (.string, .number): return .value(-1)
        case (.bool, .string), (.number, .string): return .value(1)
        case (.list(let elementA), .list(let elementB)),
          (.set(let elementA), .set(let elementB)),
          (.map(let elementA), .map(let elementB)):
          a = elementA
          b = elementB
          continue
        default: break
        }
        break
      }

      let pairs: [(CtyType, CtyType)]
      switch (a.kind, b.kind) {
      // Assume that the types inside the two types unify to something
      // compatible. A second pass finds out.
      case (.tuple, .set), (.list, .set), (.list, .tuple), (.map, .object):
        return .value(-1)
      case (.set, .tuple), (.set, .list), (.tuple, .list), (.object, .map):
        return .value(1)

      // Two object or tuple types could have a new supertype, from the
      // unification of each attribute or element. Unify tries that if the
      // order is not enough. Here only the simple cases are handled.
      case (.object(let objectA), .object(let objectB)):
        guard objectA.attributeNames == objectB.attributeNames else { return .value(0) }
        pairs = Array(zip(objectA.attributeTypes, objectB.attributeTypes))
      case (.tuple(let typesA), .tuple(let typesB)):
        guard typesA.count == typesB.count else { return .value(0) }
        pairs = Array(zip(typesA, typesB))
      default:
        return .value(0)
      }

      var hasASuper = false
      var hasBSuper = false
      return Trampoline.forEach(pairs) { a, b in
        compareTypes(a, b).map { comparison in
          if comparison < 0 {
            hasASuper = true
          } else if comparison > 0 {
            hasBSuper = true
          }
        }
      }.map {
        switch (hasASuper, hasBSuper) {
        case (true, false): -1
        case (false, true): 1
        default: 0
        }
      }
    }
  }
}
