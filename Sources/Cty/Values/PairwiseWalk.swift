/// The result of comparing two values, or one pair of values in them.
enum PairEquality {
  case equal
  case notEqual
  case unknown
}

/// The rules of one kind of equality, for ``CtyValue/walkPairs(_:_:by:)``.
///
/// The walk goes through two values together, through the elements of
/// lists, maps, sets, tuples and objects. The rules decide the pairs that
/// the walk does not look into, such as unknown values and nulls, and how
/// the results of the pairs combine into one result.
protocol PairwiseEquality {
  /// How the walk compares two capsule values.
  var capsules: CapsuleEquality { get }

  /// How the walk compares two sets.
  var sets: SetEquality { get }

  /// The result for a pair, or the two values that the walk compares by
  /// their content.
  func visit(_ a: CtyValue, _ b: CtyValue) -> PairVisit

  /// The result so far, combined with the result of the next pair in
  /// depth-first order. The walk starts with ``PairEquality/equal``.
  func combine(_ soFar: PairEquality, _ next: PairEquality) -> PairEquality

  /// Whether the walk can stop with the result, because more pairs cannot
  /// change it.
  func isSettled(_ result: PairEquality) -> Bool
}

/// What the rules of an equality decide for a pair of values.
enum PairVisit {
  /// The pair has this result. The walk does not look into it.
  case decided(PairEquality)
  /// The walk compares these values by their content. They are known,
  /// not null and not marked, and they have the same type.
  case compare(CtyValue, CtyValue)
}

/// How to compare two capsule values.
enum CapsuleEquality {
  /// With `rawEquals` of the capsule operations, or else by identity.
  case raw
  /// With `equals` of the capsule operations, or else as ``raw``.
  case full
}

/// How to compare two sets.
enum SetEquality {
  /// The elements of the two sets pair up in the fixed order of the sets.
  /// Two sets are equal if each pair is equal.
  case inOrder
  /// Two sets are equal if each element of one set is equal to an
  /// element of the other set, with the same hash. An element matches
  /// only if the result of its pair is ``PairEquality/equal``. If a set
  /// has an unknown element, the result is ``PairEquality/unknown``.
  case byMembership
}

extension CtyValue {
  /// Compares two values with the rules of an equality.
  ///
  /// The walk keeps the pairs still to compare in an array, so values of
  /// any depth, sets in sets included, do not grow the stack.
  ///
  /// To find an element of a set in another set, the walk compares the
  /// element to each candidate. If that takes more than one pair, the
  /// pairs go in a scope of their own, whose result tells only whether the
  /// candidate matches. The search then goes on to the next candidate or
  /// the next element.
  static func walkPairs<Rules: PairwiseEquality>(
    _ a: CtyValue, _ b: CtyValue, by rules: Rules
  ) -> PairEquality {
    // The pairs still to compare, the next one last.
    var pending = [Pending.pair(a, b)]
    // The scopes in progress. The first is the whole comparison. Each
    // other one compares an element of a set to a candidate.
    var scopes = [Scope(base: 0)]
    // The search that waits for each scope after the first.
    var searches: [SetSearch] = []
    walk: while true {
      var search: SetSearch?
      var step: SetSearch.Step
      if pending.count == scopes[scopes.count - 1].base {
        // The scope has no pairs left, or it is settled.
        let finished = scopes.removeLast()
        guard var waiting = searches.popLast() else { return finished.result }
        step = waiting.advance(matched: finished.result == .equal)
        search = waiting
      } else {
        let content: Content
        switch pending.removeLast() {
        case .decided(let decided): content = .done(decided)
        case .pair(let a, let b): content = compare(a, b, by: rules, pending: &pending)
        }
        switch content {
        case .done(let result):
          step = .done(result)
        case .elements:
          continue walk
        case .search(var started):
          step = started.start()
          search = started
        }
      }

      // The search goes on until it has its result, or a candidate needs
      // a scope.
      while case .compare(let x, let y) = step {
        let base = pending.count
        switch compare(x, y, by: rules, pending: &pending) {
        case .done(let result):
          step = search!.advance(matched: result == .equal)
        case .elements:
          scopes.append(Scope(base: base))
          searches.append(search!)
          continue walk
        case .search(var inner):
          // The candidate is a set too. Its search gives the result of the
          // scope of the candidate.
          scopes.append(Scope(base: base))
          searches.append(search!)
          step = inner.start()
          search = inner
        }
      }

      guard case .done(let pairResult) = step else { continue }
      let top = scopes.count - 1
      scopes[top].result = rules.combine(scopes[top].result, pairResult)
      if rules.isSettled(scopes[top].result) {
        if top == 0 { return scopes[0].result }
        pending.removeSubrange(scopes[top].base...)
      }
    }
  }

  /// A pair of values for ``walkPairs(_:_:by:)`` to compare, or a result
  /// that it found as it went into two values.
  private enum Pending {
    case pair(CtyValue, CtyValue)
    case decided(PairEquality)
  }

  /// A part of the walk of ``walkPairs(_:_:by:)``, with its pairs above
  /// `base` in the pending pairs.
  private struct Scope {
    let base: Int
    var result = PairEquality.equal

    init(base: Int) {
      self.base = base
    }
  }

  /// Compares two values with the rules, as far as one level goes.
  private static func compare<Rules: PairwiseEquality>(
    _ a: CtyValue, _ b: CtyValue, by rules: Rules, pending: inout [Pending]
  ) -> Content {
    switch rules.visit(a, b) {
    case .decided(let decided): return .done(decided)
    case .compare(let a, let b): return compareContent(a, b, rules: rules, pending: &pending)
    }
  }

  /// What ``compareContent(_:_:rules:pending:)`` found.
  private enum Content {
    /// The result of the pair.
    case done(PairEquality)
    /// The pairs of the elements are in the pending pairs.
    case elements
    /// The two sets are equal if the search finds each element of one in
    /// the other.
    case search(SetSearch)
  }

  /// The search for each element of one set in another set, then for
  /// each element of that set in the first.
  private struct SetSearch {
    /// What the search does next.
    enum Step {
      /// It has its result.
      case done(PairEquality)
      /// It needs to know if these values are equal.
      case compare(CtyValue, CtyValue)
    }

    let elementType: CtyType
    var from: CtySet.Set<Storage>
    var to: CtySet.Set<Storage>
    var isReversed = false
    /// The elements of `from` with their candidates in `to`.
    var elements: [(element: Storage, candidates: [Storage])] = []
    var elementIndex = 0
    var candidateIndex = 0

    init(_ from: CtySet.Set<Storage>, _ to: CtySet.Set<Storage>, elementType: CtyType) {
      self.elementType = elementType
      self.from = from
      self.to = to
    }

    /// The first step of the search.
    mutating func start() -> Step {
      // An element without candidates is in no bucket of the other set.
      elements = []
      for (hash, bucket) in from.buckets {
        guard let candidates = to.buckets[hash] else { return .done(.notEqual) }
        for element in bucket { elements.append((element, candidates)) }
      }
      elementIndex = 0
      candidateIndex = 0
      return current()
    }

    /// The step after the comparison of the current element and
    /// candidate.
    mutating func advance(matched: Bool) -> Step {
      if matched {
        elementIndex += 1
        candidateIndex = 0
      } else {
        candidateIndex += 1
        if candidateIndex == elements[elementIndex].candidates.count {
          return .done(.notEqual)
        }
      }
      return current()
    }

    private mutating func current() -> Step {
      if elementIndex == elements.count {
        if isReversed { return .done(.equal) }
        isReversed = true
        swap(&from, &to)
        return start()
      }
      let (element, candidates) = elements[elementIndex]
      return .compare(
        CtyValue(type: elementType, storage: element),
        CtyValue(type: elementType, storage: candidates[candidateIndex]))
    }
  }

  /// Compares two known, non-null, unmarked values of the same type by
  /// their content. For two collections or structures, it adds the pairs
  /// of their elements to `pending`, or gives the search of two sets.
  private static func compareContent<Rules: PairwiseEquality>(
    _ a: CtyValue, _ b: CtyValue, rules: Rules, pending: inout [Pending]
  ) -> Content {
    switch (a.storage, b.storage) {
    case (.bool(let x), .bool(let y)):
      return .done(x == y ? .equal : .notEqual)
    case (.number(let x, _), .number(let y, _)):
      return .done(rawNumberEqual(x, y) ? .equal : .notEqual)
    case (.string(let x), .string(let y)):
      // Both strings are in NFC, so canonical equivalence, which String
      // uses, is the same as equal scalars.
      return .done(x == y ? .equal : .notEqual)
    case (.capsule(let x), .capsule(let y)):
      let result = capsuleEquality(x, y, of: a.type, rules.capsules)
      // Marked results trigger a precondition failure.
      result.assertUnmarked()
      if !result.isKnown { return .done(.unknown) }
      return .done(!result.isNull && result.boolValue ? .equal : .notEqual)
    case (.compound(let x), .compound(let y)):
      if rules.sets == .byMembership, case (.set(let s1), .set(let s2)) = (x.content, y.content) {
        // The buckets need no sort, unlike the values of a set.
        let hasUnknown = { (set: CtySet.Set<Storage>) -> Bool in
          set.buckets.values.contains { bucket in
            bucket.contains {
              if case .unknown = $0 { return true }
              return false
            }
          }
        }
        if hasUnknown(s1) || hasUnknown(s2) { return .done(.unknown) }
        return .search(SetSearch(s1, s2, elementType: a.type.elementType))
      }
      if let result = addElementPairs(x, y, of: a.type, to: &pending) { return .done(result) }
      return .elements
    default:
      return .done(.notEqual)
    }
  }

  /// Adds the pairs of elements of two collections or structures of the
  /// type to `pending`, so that the first pair comes off first. It gives
  /// nil, or the result if the two have different lengths.
  private static func addElementPairs(
    _ x: ValueNode, _ y: ValueNode, of type: CtyType, to pending: inout [Pending]
  ) -> PairEquality? {
    let start = pending.count
    switch (x.content, y.content) {
    case (.elements(let a), .elements(let b)):
      // A list can have a different length. A tuple of one type cannot.
      if a.count != b.count { return .notEqual }
      if case .tuple(let node) = type.storage {
        for (index, elementType) in node.types.enumerated() {
          pending.append(
            .pair(
              CtyValue(type: elementType, storage: a[index]),
              CtyValue(type: elementType, storage: b[index])))
        }
      } else {
        let elementType = type.elementType
        for index in a.indices {
          pending.append(
            .pair(
              CtyValue(type: elementType, storage: a[index]),
              CtyValue(type: elementType, storage: b[index])))
        }
      }
    case (.attributes(let a), .attributes(let b)):
      if case .object(let node) = type.storage {
        // The attributes of an object come from its type.
        for (name, attributeType) in zip(node.attributeNames, node.types) {
          pending.append(
            .pair(
              CtyValue(type: attributeType, storage: a[name]!),
              CtyValue(type: attributeType, storage: b[name]!)))
        }
      } else {
        // Two maps of different sizes are not equal. Otherwise a key that
        // only one map has makes them not equal.
        if a.count != b.count { return .notEqual }
        let elementType = type.elementType
        for (key, value) in a.sortedByUTF8() {
          guard let other = b[key] else {
            pending.append(.decided(.notEqual))
            continue
          }
          pending.append(
            .pair(
              CtyValue(type: elementType, storage: value),
              CtyValue(type: elementType, storage: other)))
        }
      }
    case (.set(let a), .set(let b)):
      // The elements of a set are in a fixed order (see SetRules.less), so
      // equal sets give their elements in the same order.
      let aValues = a.values
      let bValues = b.values
      if aValues.count != bValues.count { return .notEqual }
      let elementType = type.elementType
      for (x, y) in zip(aValues, bValues) {
        pending.append(
          .pair(CtyValue(type: elementType, storage: x), CtyValue(type: elementType, storage: y)))
      }
    default:
      return .notEqual
    }
    pending[start...].reverse()
    return nil
  }

  /// Whether two capsule values of the type are equal, as a bool value.
  ///
  /// Without capsule operations, a capsule value is equal only to itself.
  ///
  /// - Precondition: `equals` of the capsule operations, if the comparison
  ///   uses it, returns a bool value.
  static func capsuleEquality(
    _ x: CapsuleBox, _ y: CapsuleBox, of type: CtyType, _ capsules: CapsuleEquality
  ) -> CtyValue {
    let ops = type.capsuleOperations
    if capsules == .full, let equals = ops.equals {
      let result = equals(x.value, y.value)
      precondition(
        result.type == .bool,
        "the equality of \(type) gave a \(result.type) value, not a bool"
      )
      return result
    }
    if let rawEquals = ops.rawEquals { return .bool(rawEquals(x.value, y.value)) }
    return .bool(x.isIdentical(to: y))
  }
}
