// These walk the value with a stack on the heap, not by recursion.

extension CtyValue {
  /// Calls `body` with the value and its path, then with each value in it
  /// at any depth, parents before children, in the order of ``elements``.
  /// The step into an object gets an attribute; the step into a list, a
  /// map, a set or a tuple indexes with the key, and the key of a set
  /// element is the element.
  ///
  /// The walk does not go into a value for which `body` returns
  /// ``CtyWalkContinuation/skipChildren``, nor into a null or unknown value. An error from `body` stops the walk.
  /// For an error about the value, a ``CtyPathError`` at the path tells the
  /// caller where it is.
  ///
  /// The marks of a value do not stop the walk: `body` sees them, and the
  /// walk goes into the value without them.
  public func walk<E: Error>(_ body: (CtyPath, CtyValue) throws(E) -> CtyWalkContinuation) throws(E)
  {
    var iterator = deepValues.makeIterator()
    while let (path, value) = iterator.next() {
      if try body(path, value) == .skipChildren {
        iterator.skipChildren()
      }
    }
  }

  /// The value and each value in it at any depth, with their paths, in the
  /// order of ``walk(_:)``.
  public var deepValues: DeepValues {
    DeepValues(root: self)
  }

  /// The value with each value in it replaced by the result of `body`, at
  /// any depth. `body` sees the children of a value first, so for a list
  /// of strings it sees each string, then the new list of its results.
  ///
  /// A rebuilt collection or structure keeps the marks of the value. An
  /// error from `body` stops the transform. For an error about the value,
  /// a ``CtyPathError`` at the path tells the caller where it is.
  ///
  /// - Throws: The first error from `body`, or a ``CtyPathError`` at the
  ///   path of a collection whose new elements break its rules, such as
  ///   one element type in a list.
  public func transformed(
    _ body: (CtyPath, CtyValue) throws -> CtyValue
  ) throws -> CtyValue {
    try transformed(entering: { _, value in value }, exiting: body)
  }

  /// Calls `body` with the value, then with each value in it at any depth,
  /// parents before children, in the order of ``elements``. It stops when
  /// `body` returns `false`.
  func forEachDeepValue(_ body: (CtyValue) -> Bool) {
    var stack = [self]
    while let value = stack.popLast() {
      if !body(value) { return }
      // Null and unknown values have no values in them.
      if value.isNull || !value.isKnown { continue }
      // The body has seen the marks, so the children are read without
      // them.
      let raw = value.unmarked().value
      if raw.canIterateElements {
        stack.append(contentsOf: raw.elements.reversed().map(\.value))
      }
    }
  }

  /// The value with each value in it replaced, at any depth, before and
  /// after the transform goes into it.
  ///
  /// A rebuilt collection or structure keeps the marks of the value that
  /// `enter` gave.
  ///
  /// - Parameters:
  ///   - enter: Gets each value before its children. The transform goes into
  ///     the value that it returns.
  ///   - exit: Gets each value after its children, rebuilt from their
  ///     results, and returns the result for that value, as in
  ///     ``transformed(_:)``.
  /// - Throws: The first error from a closure, or a ``CtyPathError`` at the
  ///   path of a collection whose new elements break its rules.
  public func transformed(
    entering enter: (CtyPath, CtyValue) throws -> CtyValue,
    exiting exit: (CtyPath, CtyValue) throws -> CtyValue
  ) throws -> CtyValue {
    func frame(_ path: CtyPath, _ value: CtyValue) throws -> TransformFrame {
      let value = try enter(path, value)
      let raw = value.unmarked().value
      // A null or unknown value has no children, and nor has an empty
      // collection or structure. These stay as they are.
      guard !raw.isNull, raw.isKnown, raw.canIterateElements, raw.elementCount > 0 else {
        return TransformFrame(value: value, children: [])
      }
      let isObject = raw.type.isObjectType
      let children = raw.elements.map { key, element in
        (
          step: isObject ? CtyPathStep.attribute(key.stringValue) : .index(key),
          key: key, value: element
        )
      }
      return TransformFrame(value: value, children: children)
    }

    // The path of the value on the top of the stack.
    var path = CtyPath()
    var stack = [try frame(path, self)]
    while true {
      let last = stack.count - 1
      if stack[last].results.count < stack[last].children.count {
        let child = stack[last].children[stack[last].results.count]
        path.append(child.step)
        stack.append(try frame(path, child.value))
        continue
      }
      let top = stack.removeLast()
      var result = top.value
      if !top.children.isEmpty {
        let marks = top.value.marks
        let type = top.value.type
        do throws(CtyError) {
          /// The results, with the key of each child.
          func elements() -> [String: CtyValue] {
            Dictionary(
              uniqueKeysWithValues: zip(top.children.lazy.map(\.key.stringValue), top.results))
          }
          switch type.kind {
          case .list: result = try .list(top.results)
          case .set: result = try .set(top.results)
          case .map: result = try .map(elements())
          case .tuple: result = .tuple(top.results)
          case .object: result = .object(elements())
          case .bool, .number, .string, .dynamic, .capsule:
            preconditionFailure("a \(type.friendlyName) value has no children")
          }
        } catch {
          throw CtyPathError(path: path, error)
        }
        result = result.withMarks(marks)
      }
      result = try exit(path, result)
      if stack.isEmpty { return result }
      path.removeLast()
      stack[stack.count - 1].results.append(result)
    }
  }
}

/// A value that a transform is in, with the results of its children so
/// far.
private struct TransformFrame {
  /// The value that enter gave.
  let value: CtyValue
  /// The keys and values of its children, if the transform goes into it.
  let children: [(step: CtyPathStep, key: CtyValue, value: CtyValue)]
  var results: [CtyValue] = []
}

/// What a walk of a value does after it visits one value.
public enum CtyWalkContinuation: Hashable, Sendable {
  /// Visit the values in the value.
  case visitChildren

  /// Do not go into the value.
  case skipChildren
}

extension CtyValue {
  /// The value and each value in it at any depth, with their paths: the
  /// sequence of ``CtyValue/deepValues``.
  ///
  /// The iterator changes one path in place as it goes. A path that the
  /// caller keeps after the next step costs a copy of the path.
  public struct DeepValues: Sequence {
    let root: CtyValue

    /// An iterator that gives the value first, then each value in it, depth
    /// first.
    public func makeIterator() -> Iterator {
      Iterator(root: root)
    }

    /// The iterator of the values.
    public struct Iterator: IteratorProtocol {
      /// A value still to visit, with the step to it and the number of steps
      /// in its path.
      private struct Entry {
        let depth: Int
        let step: CtyPathStep?
        let value: CtyValue
      }

      private var stack: [Entry]
      private var path = CtyPath()
      /// The value that `next` gave last, whose children are not on the stack
      /// yet.
      private var pending: CtyValue?

      init(root: CtyValue) {
        stack = [Entry(depth: 0, step: nil, value: root)]
      }

      /// The walk does not go into the value that `next` gave last.
      mutating func skipChildren() {
        pending = nil
      }

      /// The next path and value, or `nil` after the last value.
      public mutating func next() -> (path: CtyPath, value: CtyValue)? {
        if let value = pending {
          pending = nil
          pushChildren(of: value)
        }
        guard let entry = stack.popLast() else { return nil }
        if let step = entry.step {
          path.truncate(to: entry.depth - 1)
          path.append(step)
        }
        pending = entry.value
        return (path, entry.value)
      }

      private mutating func pushChildren(of value: CtyValue) {
        // Null and unknown values have no values in them.
        if value.isNull || !value.isKnown { return }
        // The caller has seen the marks, so the children are read without
        // them. They can have marks of their own.
        let raw = value.unmarked().value
        let depth = path.count + 1
        if raw.type.isObjectType {
          for (key, element) in raw.elements.reversed() {
            stack.append(Entry(depth: depth, step: .attribute(key.stringValue), value: element))
          }
        } else if raw.canIterateElements {
          for (key, element) in raw.elements.reversed() {
            stack.append(Entry(depth: depth, step: .index(key), value: element))
          }
        }
      }
    }
  }
}
