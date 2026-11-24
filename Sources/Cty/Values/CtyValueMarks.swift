/// A mark: a label attached to a value that travels with the value through
/// operations, such as "sensitive".
///
/// A mark can be any value that is `Hashable` and `Sendable`. Give marks a
/// type of their own, so that the type is a namespace for the marks. The
/// type can be private, so that only the code that defines it can make and
/// read its marks.
public struct CtyMark: Hashable, Sendable {
  /// The value of the mark.
  public let base: any Hashable & Sendable

  /// A mark with the given value. A ``CtyMark`` gives the same mark.
  public init(_ base: any Hashable & Sendable) {
    if let mark = base as? CtyMark {
      self = mark
    } else {
      self.base = base
    }
  }

  // AnyHashable is not Sendable, so the mark keeps its value and compares
  // it as an AnyHashable. That keeps the rules of AnyHashable, which make
  // equal numbers of different integer types the same mark.

  /// Whether both marks have equal values.
  public static func == (lhs: CtyMark, rhs: CtyMark) -> Bool {
    AnyHashable(lhs.base) == AnyHashable(rhs.base)
  }

  /// Hashes the value of the mark.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(AnyHashable(base))
  }
}

/// A set of marks.
public struct CtyValueMarks: Hashable, Sendable, Collection {
  private var marks: Set<CtyMark>

  /// A set with the given marks. A ``CtyValueMarks`` among them adds its
  /// own marks.
  public init(_ marks: any Hashable & Sendable...) {
    self.marks = []
    for mark in marks {
      if let set = mark as? CtyValueMarks {
        self.marks.formUnion(set.marks)
      } else {
        self.marks.insert(CtyMark(mark))
      }
    }
  }

  init(_ marks: Set<CtyMark>) {
    self.marks = marks
  }

  /// Whether the set has the mark.
  public func contains(_ mark: some Hashable & Sendable) -> Bool {
    marks.contains(CtyMark(mark))
  }

  /// Adds the mark, if the set does not have it.
  public mutating func insert(_ mark: some Hashable & Sendable) {
    marks.insert(CtyMark(mark))
  }

  /// Adds each of the marks that the set does not have.
  public mutating func insert(contentsOf marks: some Sequence<any Hashable & Sendable>) {
    for mark in marks {
      insert(mark)
    }
  }

  /// Removes the mark, if the set has it.
  public mutating func remove(_ mark: some Hashable & Sendable) {
    marks.remove(CtyMark(mark))
  }

  /// A set with the marks of both sets.
  public func union(_ other: CtyValueMarks) -> CtyValueMarks {
    CtyValueMarks(marks.union(other.marks))
  }

  /// Adds the marks of the other set.
  public mutating func formUnion(_ other: CtyValueMarks) {
    marks.formUnion(other.marks)
  }

  /// The number of marks.
  public var count: Int { marks.count }

  /// The position of the first mark. The marks have no fixed order.
  public var startIndex: Set<CtyMark>.Index { marks.startIndex }

  /// The position after the last mark.
  public var endIndex: Set<CtyMark>.Index { marks.endIndex }

  /// The position after the given position.
  public func index(after index: Set<CtyMark>.Index) -> Set<CtyMark>.Index {
    marks.index(after: index)
  }

  /// The mark at the position.
  public subscript(position: Set<CtyMark>.Index) -> CtyMark { marks[position] }
}

/// A set of marks at a path in a value.
public struct CtyPathValueMarks: Equatable, Sendable {
  /// The path of the value that has the marks.
  public var path: CtyPath

  /// The marks of the value at the path.
  public var marks: CtyValueMarks

  /// Marks at a path.
  public init(path: CtyPath, marks: CtyValueMarks) {
    self.path = path
    self.marks = marks
  }
}

/// How much of a value an operation on marks works on.
public enum CtyMarkDepth: Hashable, Sendable {
  /// Only the value itself.
  case shallow

  /// The value and the values in it at any depth.
  case recursive
}

extension CtyValue {
  /// The unmarked storage and the marks of a value.
  private var markParts: (storage: Storage, marks: CtyValueMarks?) {
    if case .marked(let storage, let marks) = storage { return (storage, marks) }
    return (storage, nil)
  }

  /// Whether the value has at least one mark. Unmark a marked value before
  /// you read it, with ``unmarked()``.
  public var isMarked: Bool {
    if case .marked = storage { return true }
    return false
  }

  /// Whether the value has the mark. With the depth
  /// ``CtyMarkDepth/recursive``, whether the value or a value in it has it.
  public func hasMark(
    _ mark: some Hashable & Sendable, depth: CtyMarkDepth = .shallow
  ) -> Bool {
    if depth == .shallow { return markParts.marks?.contains(mark) ?? false }
    let mark = CtyMark(mark)
    var found = false
    forEachDeepValue { value in
      if value.hasMark(mark) { found = true }
      return !found
    }
    return found
  }

  /// The marks of the value that are of the given type, in no fixed order.
  ///
  /// With the depth ``CtyMarkDepth/recursive``, the result also has the
  /// marks of the values in the value. A mark can then appear more than
  /// once, if more than one value has it.
  public func marks<T>(ofType type: T.Type, depth: CtyMarkDepth = .shallow) -> [T] {
    if depth == .shallow { return marks.compactMap { $0.base as? T } }
    var result: [T] = []
    forEachDeepValue { value in
      result += value.marks(ofType: type)
      return true
    }
    return result
  }

  /// Whether the value, or a value in it at any depth, has a mark.
  ///
  /// It walks the whole value. Use ``isMarked`` if the value itself is
  /// enough.
  public var containsMarks: Bool {
    var found = false
    forEachDeepValue { value in
      if value.isMarked { found = true }
      return !found
    }
    return found
  }

  /// Stops the program if the value is marked.
  func assertUnmarked() {
    precondition(!isMarked, "the value has marks; remove them first")
  }

  /// The marks of the value. The set is empty if the value has no marks.
  public var marks: CtyValueMarks {
    markParts.marks ?? CtyValueMarks()
  }

  /// Whether the two values have the same marks.
  public func hasSameMarks(as other: CtyValue) -> Bool {
    markParts.marks == other.markParts.marks
  }

  /// The value with the mark added to its marks.
  ///
  /// A marked value works with the operations, which give results with
  /// the marks of their operands. It does not work with the reads of its
  /// content, such as ``stringValue``: unmark it first with
  /// ``unmarked()``, and handle its marks. An application that never marks
  /// a value never gets a marked value.
  ///
  /// Use ``withMarks(_:)`` to add a set of marks. A ``CtyValueMarks`` adds
  /// its own marks here too.
  public func marked(_ mark: some Hashable & Sendable) -> CtyValue {
    withMarks(CtyValueMarks(mark))
  }

  /// The value without its marks, and its marks. The marks are empty if
  /// the value has none.
  public func unmarked() -> (value: CtyValue, marks: CtyValueMarks) {
    let (storage, marks) = markParts
    return (CtyValue(type: type, storage: storage), marks ?? CtyValueMarks())
  }

  /// The value without the marks that are in the given depth, and all of the
  /// marks that it removed.
  public func unmarked(_ depth: CtyMarkDepth) -> (value: CtyValue, marks: CtyValueMarks) {
    if depth == .shallow { return unmarked() }
    var marks = CtyValueMarks()
    let (value, _) = rewritingMarks { mark, _ in
      marks.insert(mark)
      return (.drop, nil)
    }
    return (value, marks)
  }

  /// The value without its marks and without the marks of the values in it
  /// at any depth, and the marks that it removed with their paths.
  ///
  /// Each path is in the result at most once. A set has no marks in its
  /// elements, because a set value takes the marks of its elements.
  public func unmarkedWithPaths() -> (value: CtyValue, pathMarks: [CtyPathValueMarks]) {
    var pathMarks: [CtyPathValueMarks] = []
    let (value, _) = rewritingMarks { mark, path in
      // The marks of one path come one after the other.
      if let last = pathMarks.indices.last, pathMarks[last].path == path {
        pathMarks[last].marks.insert(mark)
      } else {
        pathMarks.append(CtyPathValueMarks(path: path, marks: CtyValueMarks(mark)))
      }
      return (.drop, nil)
    }
    return (value, pathMarks)
  }

  /// The value with the marks added at their paths. A path that the value
  /// does not have gets no marks.
  public func withMarks(at pathMarks: [CtyPathValueMarks]) -> CtyValue {
    if pathMarks.isEmpty { return self }
    // Marks do not change the type of a value, so each rebuilt collection
    // keeps its element type and the transform cannot throw.
    return try! transformed(
      entering: { _, value in value },
      exiting: { path, value in
        for pathMark in pathMarks where pathMark.path == path {
          return value.withMarks(pathMark.marks)
        }
        return value
      })
  }

  /// The value with the marks of the sets added to its own marks.
  public func withMarks(_ markSets: CtyValueMarks...) -> CtyValue {
    withMarks(markSets)
  }

  /// The value with the marks of the sets added to its own marks.
  func withMarks(_ markSets: [CtyValueMarks]) -> CtyValue {
    let (storage, ownMarks) = markParts
    var marks = ownMarks ?? CtyValueMarks()
    for set in markSets {
      marks.formUnion(set)
    }
    if marks.isEmpty { return self }
    return CtyValue(type: type, storage: .marked(storage, marks))
  }

  /// The value with the marks of the source values added to its own
  /// marks.
  ///
  /// Use it in your own operations that read values, to give the result
  /// the marks of the operands.
  public func withSameMarks(as sources: CtyValue...) -> CtyValue {
    withMarks(sources.map(\.marks))
  }
}
