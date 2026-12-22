extension CtySet {
  /// The operations that decide which values are members of a set.
  ///
  /// The methods must keep their contracts for each value that goes in the
  /// set.
  protocol Rules<Element>: Sendable {
    /// The type of the values in the set.
    associatedtype Element

    /// An integer that more or less identifies the value.
    ///
    /// Values that are not equivalent can have the same hash. That makes
    /// the set slower, but not wrong.
    func hash(_ value: Element) -> UInt32

    /// Whether two values are the same member of a set. A set never holds
    /// two equivalent values, and if two are added, it is not defined which
    /// one stays.
    ///
    /// Equivalent values must have the same hash.
    func equivalent(_ a: Element, _ b: Element) -> Bool

    /// Whether the other rules are the same as these rules, for the same
    /// element type.
    func sameRules(_ other: any Rules<Element>) -> Bool
  }

  /// Rules that also give an order to the values. A set with these rules
  /// gives its values in that order.
  ///
  /// If the order is not total, the order of the values that it does not
  /// order is not defined, but it is the same each time for one version of
  /// this package.
  protocol OrderedRules<Element>: Rules {
    /// Whether the first value comes before the second. It is false if the
    /// second comes first, or if the two have no defined order.
    func less(_ a: Element, _ b: Element) -> Bool
  }
}
