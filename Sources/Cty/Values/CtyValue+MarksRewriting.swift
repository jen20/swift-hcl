// The rewrite walks the value with a stack on the heap, not by recursion.

extension CtyValue {
  /// What to do with one mark at one path of a value. A ``MarkRule``
  /// decides it.
  public enum MarkAction: Hashable, Sendable {
    /// Keep the mark at the path, and give no later rule the mark.
    case keep

    /// Drop the mark at the path, and give no later rule the mark.
    case drop

    /// Add the mark to the top-level value as well, so that the mark applies
    /// to all of it. The mark stays at the path too.
    case expand

    /// Remove the mark at the path, and put the given mark in its place.
    /// Use it when values cross between systems that use different marks
    /// for similar ideas.
    case replace(CtyMark)
  }

  /// A function that decides what to do with one mark at one path of a
  /// value, for ``rewritingMarks(_:)-(MarkRule...)``.
  ///
  /// It returns an action, or `nil` to take no action and let a later rule
  /// decide. It can also return an error, which the rewrite collects. The
  /// rewrite still takes the action and goes on.
  ///
  /// Rules suit marks that are independent of each other and of the values
  /// they are on, on values that have few marks. Otherwise, use a
  /// transform.
  public typealias MarkRule = (_ mark: CtyMark, _ path: CtyPath) -> (
    action: MarkAction?, error: (any Error)?
  )

  /// Visits each mark at each path of the value, at any depth, and changes
  /// the marks as the rules decide. Nothing else of the value changes.
  ///
  /// For each mark at each path, the rules are called in order until one
  /// returns an action. The elements of a set have no marks, because a set
  /// value takes the marks of its elements.
  ///
  /// The errors that the rules return come back in the order the rewrite
  /// met them. An error at a path that is not empty is a ``CtyPathError``.
  public func rewritingMarks(_ rules: MarkRule...) -> (value: CtyValue, errors: [any Error]) {
    rewritingMarks(rules)
  }

  /// See ``rewritingMarks(_:)-(MarkRule...)``.
  public func rewritingMarks(_ rules: [MarkRule]) -> (value: CtyValue, errors: [any Error]) {
    var topMarks = CtyValueMarks()
    var errors: [any Error] = []

    /// A value that the rewrite is in.
    struct Frame {
      /// The value without its marks.
      let raw: CtyValue
      /// The marks of the value after the rewrite of its own marks.
      let marks: CtyValueMarks
      /// Whether the value must be rebuilt.
      var changed: Bool
      /// The steps into the children and their values.
      let children: [(step: CtyPathStep, key: String?, value: CtyValue)]
      var next = 0
      /// The new storage of each changed child, by index.
      var newChildren: [Int: Storage] = [:]
    }

    func enter(_ path: CtyPath, _ value: CtyValue) -> Frame {
      let (raw, givenMarks) = value.unmarked()
      var marks = givenMarks
      var changed = false
      for mark in givenMarks {
        rules: for rule in rules {
          let (action, error) = rule(mark, path)
          if let error {
            errors.append(path.isEmpty ? error : CtyPathError(path: path, error))
          }
          switch action {
          case nil:
            continue rules
          case .keep:
            break rules
          case .expand:
            topMarks.insert(mark)
            break rules
          case .drop:
            changed = true
            marks.remove(mark)
            break rules
          case .replace(let newMark):
            changed = true
            marks.remove(mark)
            marks.insert(newMark)
            break rules
          }
        }
      }

      // Primitive values, sets and capsule values have no marks inside
      // them. A set takes the marks of its elements.
      var children: [(step: CtyPathStep, key: String?, value: CtyValue)] = []
      if !raw.isNull && raw.isKnown {
        switch raw.type.kind {
        case .list, .tuple:
          children = raw.elements.map { key, element in (.index(key), nil, element) }
        case .map:
          children = raw.elements.map { key, element in
            (.index(key), key.stringValue, element)
          }
        case .object:
          children = raw.elements.map { key, element in
            (.attribute(key.stringValue), key.stringValue, element)
          }
        case .set, .bool, .number, .string, .dynamic, .capsule:
          break
        }
      }
      return Frame(raw: raw, marks: marks, changed: changed, children: children)
    }

    /// The new value of the frame, or `nil` if it has not changed.
    func exit(_ frame: Frame) -> CtyValue? {
      guard frame.changed else { return nil }
      var raw = frame.raw
      if !frame.newChildren.isEmpty, case .compound(let node) = raw.storage {
        switch node.content {
        case .elements(var storages):
          for (index, storage) in frame.newChildren {
            storages[index] = storage
          }
          raw = CtyValue(type: raw.type, storage: .compound(ValueNode(.elements(storages))))
        case .attributes(var storages):
          for (index, storage) in frame.newChildren {
            storages[frame.children[index].key!] = storage
          }
          raw = CtyValue(type: raw.type, storage: .compound(ValueNode(.attributes(storages))))
        case .set:
          preconditionFailure("a set has no marks in its elements")
        }
      }
      return raw.withMarks(frame.marks)
    }

    // The path of the value on the top of the stack.
    var path = CtyPath()
    var stack = [enter(path, self)]
    var result: CtyValue? = nil
    while !stack.isEmpty {
      let top = stack.count - 1
      if stack[top].next < stack[top].children.count {
        let child = stack[top].children[stack[top].next]
        stack[top].next += 1
        path.append(child.step)
        stack.append(enter(path, child.value))
        continue
      }
      let finished = stack.removeLast()
      if !stack.isEmpty { path.removeLast() }
      let newValue = exit(finished)
      if stack.isEmpty {
        result = newValue
      } else if let newValue {
        let parent = stack.count - 1
        stack[parent].changed = true
        stack[parent].newChildren[stack[parent].next - 1] = newValue.storage
      }
    }
    return ((result ?? self).withMarks(topMarks), errors)
  }
}
