/// A path to a value inside another value: a sequence of steps, each one
/// into a collection or a structure. The empty path is the value itself.
public struct CtyPath: Hashable, Sendable, RandomAccessCollection, ExpressibleByArrayLiteral {
  /// The steps of the path.
  public private(set) var steps: [CtyPathStep]

  /// A path with the given steps.
  public init(_ steps: [CtyPathStep] = []) {
    self.steps = steps
  }

  /// A path with the given steps.
  public init(arrayLiteral steps: CtyPathStep...) {
    self.steps = steps
  }

  /// The index of the first step.
  public var startIndex: Int { steps.startIndex }

  /// The index after the last step.
  public var endIndex: Int { steps.endIndex }

  /// The step at the index.
  public subscript(position: Int) -> CtyPathStep { steps[position] }

  /// The path with a step that indexes with the key added at the end.
  public func appendingIndex(_ key: CtyValue) -> CtyPath {
    CtyPath(steps + [.index(key)])
  }

  /// The path with a step that indexes with the number added at the end.
  public func appendingIndex(_ key: Int) -> CtyPath {
    appendingIndex(CtyValue.number(key))
  }

  /// The path with a step that indexes with the string added at the end.
  public func appendingIndex(_ key: String) -> CtyPath {
    appendingIndex(CtyValue.string(key))
  }

  /// The path with a step that gets the attribute added at the end.
  public func appendingAttribute(_ name: String) -> CtyPath {
    CtyPath(steps + [.attribute(name)])
  }

  /// A path with one step that indexes with the key.
  public static func index(_ key: CtyValue) -> CtyPath {
    CtyPath().appendingIndex(key)
  }

  /// A path with one step that indexes with the number.
  public static func index(_ key: Int) -> CtyPath {
    CtyPath().appendingIndex(key)
  }

  /// A path with one step that indexes with the string.
  public static func index(_ key: String) -> CtyPath {
    CtyPath().appendingIndex(key)
  }

  /// A path with one step that gets the attribute.
  public static func attribute(_ name: String) -> CtyPath {
    CtyPath().appendingAttribute(name)
  }

  /// Whether the path starts with the steps of the prefix.
  public func hasPrefix(_ prefix: CtyPath) -> Bool {
    prefix.count <= count && CtyPath(Array(steps[..<prefix.count])) == prefix
  }

  /// Whether the paths have the same steps. Keys compare by raw equality.
  public static func == (lhs: CtyPath, rhs: CtyPath) -> Bool {
    lhs.steps == rhs.steps
  }

  /// Adds the step at the end. A walk changes one path in place, so that
  /// each step costs no copy of the path.
  mutating func append(_ step: CtyPathStep) {
    steps.append(step)
  }

  /// Removes the last step.
  mutating func removeLast() {
    steps.removeLast()
  }

  /// Removes the last steps, so that the path has `count` steps.
  mutating func truncate(to count: Int) {
    steps.removeLast(steps.count - count)
  }
}

/// One step of a path, into a collection or a structure.
public enum CtyPathStep: Hashable, Sendable {
  /// Index a list, a map or a tuple with the key. The key of an element of
  /// a set is the element itself. On the path of a type, the key can be an
  /// unknown value, which stands for any key.
  case index(CtyValue)

  /// Get the attribute of an object with the name.
  case attribute(String)
}
