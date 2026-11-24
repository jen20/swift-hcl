// These walk the value with a stack on the heap, not by recursion.

extension CtyValue {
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
  ///     results, and returns the result for that value.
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
