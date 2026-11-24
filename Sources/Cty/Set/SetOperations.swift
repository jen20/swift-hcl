extension CtySet.Set {
  /// Adds the value, if no equivalent value is in the set.
  mutating func insert(_ value: Element) {
    let hash = rules.hash(value)
    if let bucket = buckets[hash], bucket.contains(where: { rules.equivalent(value, $0) }) {
      return
    }
    buckets[hash, default: []].append(value)
    count += 1
  }

  /// Removes the value, if it is in the set.
  mutating func remove(_ value: Element) {
    let hash = rules.hash(value)
    guard var bucket = buckets[hash] else { return }
    guard let index = bucket.firstIndex(where: { rules.equivalent(value, $0) }) else { return }
    bucket.remove(at: index)
    buckets[hash] = bucket.isEmpty ? nil : bucket
    count -= 1
  }

  /// Whether the set has a value that is equivalent to the given value.
  func contains(_ value: Element) -> Bool {
    guard let bucket = buckets[rules.hash(value)] else { return false }
    return bucket.contains { rules.equivalent(value, $0) }
  }

  /// Whether the set has no values.
  var isEmpty: Bool {
    buckets.isEmpty
  }

  /// The values of the set.
  ///
  /// If the rules are ``CtySet/OrderedRules``, the values are in their
  /// order. Otherwise, or if the order is not total, the order is not
  /// defined, but it is the same each time for one set in one version of
  /// this package.
  var values: [Element] {
    // Walk the buckets in the order of their hashes, so that the order is
    // always the same.
    var result: [Element] = []
    result.reserveCapacity(count)
    for hash in buckets.keys.sorted() {
      result += buckets[hash]!
    }
    if let ordered = rules as? any CtySet.OrderedRules<Element> {
      result = result.sorted(by: ordered.less)
    }
    return result
  }

  // The operations below walk the buckets in no order. The result does not
  // depend on it: `values` sorts the buckets, and each operation keeps the
  // order of the values in a bucket.

  /// A set with the values of both sets.
  ///
  /// - Precondition: Both sets have the same rules.
  func union(_ other: Self) -> Self {
    mustHaveSameRules(other)
    var result = self
    for bucket in other.buckets.values {
      for value in bucket { result.insert(value) }
    }
    return result
  }

  /// A set with the values that both sets have.
  ///
  /// - Precondition: Both sets have the same rules.
  func intersection(_ other: Self) -> Self {
    mustHaveSameRules(other)
    return filter { other.contains($0) }
  }

  /// A set with the values of this set that the other set does not have.
  ///
  /// - Precondition: Both sets have the same rules.
  func subtracting(_ other: Self) -> Self {
    mustHaveSameRules(other)
    return filter { !other.contains($0) }
  }

  /// A set with the values that only one of the sets has.
  ///
  /// - Precondition: Both sets have the same rules.
  func symmetricDifference(_ other: Self) -> Self {
    subtracting(other).union(other.subtracting(self))
  }

  /// A set with the values for which `isIncluded` is true.
  private func filter(_ isIncluded: (Element) -> Bool) -> Self {
    var result = Self(rules: rules)
    for (hash, bucket) in buckets {
      let kept = bucket.filter(isIncluded)
      if !kept.isEmpty {
        result.buckets[hash] = kept
        result.count += kept.count
      }
    }
    return result
  }
}
