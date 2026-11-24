/// A set of paths, for example the paths in a value that meet some
/// condition.
///
/// Two paths are the same member if they are equal. Index keys compare by
/// raw equality, as `==` compares values, so a path with an unknown key
/// matches a path with the same unknown key. The numbers 1 and 1.0 are the
/// same key. Attribute names compare as strings, so canonically equivalent
/// spellings of a name are the same name.
///
/// The set gives its paths in the order in which they were added. If a path
/// is already in the set, a second insertion does not move it. If it is
/// removed and added again, it goes to the end. The order does not affect
/// equality.
public struct CtyPathSet: Equatable, Sendable, Sequence, ExpressibleByArrayLiteral {
  /// The same paths as `order`, for membership and equality.
  private var members: Set<CtyPath> = []

  /// The paths in the order of their insertion.
  private var order: [CtyPath] = []

  /// An empty set.
  public init() {}

  /// A set of the paths.
  public init(_ paths: some Sequence<CtyPath>) {
    for path in paths {
      insert(path)
    }
  }

  /// A set of the paths.
  public init(arrayLiteral paths: CtyPath...) {
    self.init(paths)
  }

  /// Adds the path at the end, if the set does not have it.
  public mutating func insert(_ path: CtyPath) {
    if members.insert(path).inserted {
      order.append(path)
    }
  }

  /// Adds the path and each of its prefixes but the empty path. For
  /// `foo.bar`, it adds `foo` and `foo.bar`.
  public mutating func insertPrefixes(of path: CtyPath) {
    for end in path.indices {
      insert(CtyPath(Array(path.steps[...end])))
    }
  }

  /// Whether the set has the path.
  public func contains(_ path: CtyPath) -> Bool {
    members.contains(path)
  }

  /// Removes the path, if the set has it.
  ///
  /// - Complexity: O(*n*), where *n* is the number of paths, if the set has
  ///   the path. To remove many paths, use ``subtracting(_:)``.
  public mutating func remove(_ path: CtyPath) {
    guard members.remove(path) != nil, let index = order.firstIndex(of: path) else { return }
    order.remove(at: index)
  }

  /// The number of paths in the set.
  public var count: Int {
    order.count
  }

  /// Whether the set has no paths.
  public var isEmpty: Bool {
    order.isEmpty
  }

  /// An iterator over the paths of a ``CtyPathSet``.
  public struct Iterator: IteratorProtocol, Sendable {
    private var base: IndexingIterator<[CtyPath]>

    fileprivate init(_ paths: [CtyPath]) {
      base = paths.makeIterator()
    }

    /// The next path, or `nil` after the last one.
    public mutating func next() -> CtyPath? {
      base.next()
    }
  }

  /// An iterator over the paths, in the order in which they were added. A
  /// later change to the set does not affect it.
  public func makeIterator() -> Iterator {
    Iterator(order)
  }

  /// The paths in either set: the paths of this set in their order, then
  /// the others in the order of the other set.
  public func union(_ other: CtyPathSet) -> CtyPathSet {
    var result = self
    for path in other.order {
      result.insert(path)
    }
    return result
  }

  /// The paths in both sets, in the order of this set.
  public func intersection(_ other: CtyPathSet) -> CtyPathSet {
    CtyPathSet(order.lazy.filter(other.members.contains))
  }

  /// The paths in this set that are not in the other set, in the order of
  /// this set.
  public func subtracting(_ other: CtyPathSet) -> CtyPathSet {
    CtyPathSet(order.lazy.filter { !other.members.contains($0) })
  }

  /// The paths in one of the sets, but not in both: the paths of this set in
  /// their order, then those of the other set in its order.
  public func symmetricDifference(_ other: CtyPathSet) -> CtyPathSet {
    subtracting(other).union(other.subtracting(self))
  }

  /// Whether the sets have the same paths, in any order.
  public static func == (lhs: CtyPathSet, rhs: CtyPathSet) -> Bool {
    lhs.members == rhs.members
  }
}
