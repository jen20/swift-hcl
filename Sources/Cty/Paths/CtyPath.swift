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
    steps.starts(with: prefix.steps)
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

  /// The value at the end of the path from the value: each step applied in
  /// turn to the result of the step before it.
  ///
  /// - Throws: An error that names the step that failed, such as
  ///   `at step 1: not an object type`.
  public func apply(to value: CtyValue) throws(CtyError) -> CtyValue {
    var value = value
    for (index, step) in steps.enumerated() {
      do {
        value = try step.apply(to: value)
      } catch {
        throw CtyError("at step \(index): \(error.message)")
      }
    }
    return value
  }

  /// The value at the end of all the steps but the last, and the last
  /// step. This is for an assignment, where only the place of the last step
  /// matters, and the value there need not exist. The step is nil for the
  /// empty path, so the operation applies to the value itself.
  ///
  /// - Throws: An error from ``apply(to:)`` for the steps before the last.
  public func lastStep(of value: CtyValue) throws(CtyError) -> (
    value: CtyValue, step: CtyPathStep?
  ) {
    guard let last = steps.last else { return (value, nil) }
    return (try CtyPath(Array(steps.dropLast())).apply(to: value), last)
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

  /// The value that the step finds in the value.
  ///
  /// An index step into a set finds the key itself if the set has it, with
  /// the marks of the set. If the set could have it, but some elements are
  /// unknown, the result is an unknown value of the element type.
  ///
  /// - Throws: An error if the step does not apply to the value, such as
  ///   `cannot index a null value`.
  public func apply(to value: CtyValue) throws(CtyError) -> CtyValue {
    switch self {
    case .index(let key):
      if value.isNull {
        throw CtyError("cannot index a null value")
      }
      let type = value.type
      if type.isSetType {
        // A set has no indexes, but a walk gives the element itself as the
        // key of the step into a set. The marks of a set are on the set
        // as a whole, so the result takes them all.
        let (present, marks) = value.contains(key).unmarked()
        if !present.isKnown {
          return CtyValue.unknown(type.elementType).withMarks(marks)
        }
        if !present.boolValue {
          throw CtyError("set does not contain the requested element")
        }
        return key.withMarks(marks)
      }
      switch key.type {
      case .number:
        if !(type.isListType || type.isTupleType) {
          throw CtyError("not a list type")
        }
      case .string:
        if !type.isMapType {
          throw CtyError("not a map type")
        }
      default:
        throw CtyError("key value not number or string")
      }
      // Index puts the marks on the result.
      let has = value.hasElement(at: key).unmarked().value
      if !has.isKnown {
        return .unknown(type.elementType)
      }
      if !has.boolValue {
        throw CtyError("value does not have given index key")
      }
      return value.element(at: key)
    case .attribute(let name):
      if value.isNull {
        throw CtyError("cannot access attributes on a null value")
      }
      if !value.type.isObjectType {
        throw CtyError("not an object type")
      }
      if !value.type.hasAttribute(name) {
        throw CtyError("object has no attribute \(quoteString(name))")
      }
      return value.attribute(named: name)
    }
  }
}
