extension CtyConvert {
  /// A preference order of the types for the result of unification, as
  /// indices into the types. The most general types come first. Types
  /// that do not compare come in an undefined order, and unification then
  /// probably fails.
  static func sortTypes(_ types: [CtyType]) -> Trampoline<[Int]> {
    // Large lists often have few different types, so compare each different
    // type once and not each pair of elements.
    var numbers: [CtyType: Int] = [:]
    var groupOfIndex: [Int] = []
    for type in types {
      let group = numbers[type] ?? numbers.count
      numbers[type] = group
      groupOfIndex.append(group)
    }
    var groups = [TypeGroup](repeating: TypeGroup(), count: numbers.count)
    for (index, group) in groupOfIndex.enumerated() { groups[group].indices.append(index) }

    let pairs = groups.indices.lazy.flatMap { a in
      (a + 1..<groups.endIndex).lazy.map { b in (a, b) }
    }
    return Trampoline.forEach(pairs) { a, b in
      compareTypes(types[groups[a].indices[0]], types[groups[b].indices[0]]).map { comparison in
        if comparison == 0 { return }
        let (general, special) = comparison < 0 ? (a, b) : (b, a)
        groups[general].lessGeneral.append(special)
        groups[special].moreGeneralCount += groups[general].indices.count
      }
    }.map {
      // A topological order. The result is also the queue of types to visit,
      // so the order of visits is the order of the result. The queue starts
      // with the types that have no more general type, in their order.
      var result = types.indices.filter { groups[groupOfIndex[$0]].moreGeneralCount == 0 }
      var next = 0
      while next < result.count {
        let group = groupOfIndex[result[next]]
        next += 1
        var ready: [Int] = []
        for special in groups[group].lessGeneral {
          groups[special].moreGeneralCount -= 1
          if groups[special].moreGeneralCount == 0 { ready += groups[special].indices }
        }
        result += ready.sorted()
      }
      // The result has the full length, with zeros for types that a
      // cycle never reached.
      result += Array(repeating: 0, count: types.count - result.count)
      return result
    }
  }

  /// The types in a list that are equal.
  private struct TypeGroup {
    /// The indices of the types in the list.
    var indices: [Int] = []
    /// The groups with types that are less general than this one.
    var lessGeneral: [Int] = []
    /// The number of types in the list that are more general and that the
    /// order does not have yet.
    var moreGeneralCount = 0
  }
}
