/// The set collection that cty sets use, with rules that decide which
/// values are members.
enum CtySet {}

extension CtySet {
  /// A set: a collection in which each value is either a member or not, in
  /// no defined order.
  ///
  /// This set is a value, so a copy is a new set.
  struct Set<Element: Sendable>: Sendable {
    /// The values, in buckets by their hash.
    var buckets: [UInt32: [Element]]

    /// The number of values in the buckets. Each change of the buckets must
    /// keep it in step.
    var count: Int

    /// The rules of the set.
    let rules: any Rules<Element>

    /// An empty set with the given rules.
    init(rules: any Rules<Element>) {
      self.buckets = [:]
      self.count = 0
      self.rules = rules
    }

    /// A set with the given rules and values.
    init(rules: any Rules<Element>, values: some Sequence<Element>) {
      self.init(rules: rules)
      for value in values {
        insert(value)
      }
    }

    /// Whether the set has the given rules.
    func hasRules(_ rules: any Rules<Element>) -> Bool {
      self.rules.sameRules(rules)
    }

    /// Stops the program if the two sets do not have the same rules.
    func mustHaveSameRules(_ other: Set) {
      precondition(
        rules.sameRules(other.rules), "incompatible set rules: \(rules), \(other.rules)")
    }
  }
}
