import Cty
import HCL

extension HCLTypeExpression {
  /// A tree of types with the default values of their optional object
  /// attributes, at any depth. ``applied(to:)`` puts the defaults into a value
  /// before its conversion to the final type.
  public struct Defaults: Sendable, Equatable {
    /// The type of the node to which the defaults apply. It sets how to read
    /// ``defaultValues`` and ``children``.
    public var type: CtyType { storage.type }

    /// The default value of each object attribute, by attribute name.
    public var defaultValues: [String: CtyValue] { storage.defaultValues }

    /// A part of a type that can have defaults of its own.
    public enum Child: Hashable, Sendable {
      /// The elements of a list, a set or a map.
      case element
      /// The element at an index of a tuple.
      case index(Int)
      /// An attribute of an object.
      case attribute(String)
    }

    /// The defaults of the parts of the type.
    public var children: [Child: Defaults] { storage.children }

    private let storage: Storage

    /// Defaults for a node of the type.
    public init(
      type: CtyType, defaultValues: [String: CtyValue] = [:], children: [Child: Defaults] = [:]
    ) {
      storage = Storage(type: type, defaultValues: defaultValues, children: children)
    }

    /// The heap storage of a node, which never changes. It is a class so
    /// that the release of a deep tree does not recurse.
    private final class Storage: Sendable {
      let type: CtyType
      let defaultValues: [String: CtyValue]
      var children: [Child: Defaults] { childSlot.value }

      /// The storage of ``children``, whose release does not recurse.
      private let childSlot: ReleaseSlot<[Child: Defaults]>

      init(type: CtyType, defaultValues: [String: CtyValue], children: [Child: Defaults]) {
        self.type = type
        self.defaultValues = defaultValues
        self.childSlot = ReleaseSlot(children)
      }
    }

    /// Whether two trees have equal types, raw equal default values, and
    /// equal children.
    public static func == (lhs: Defaults, rhs: Defaults) -> Bool {
      var stack = [(lhs, rhs)]
      while let (a, b) = stack.popLast() {
        if a.storage === b.storage {
          continue
        }
        let aChildren = a.children
        let bChildren = b.children
        guard a.type == b.type, a.defaultValues == b.defaultValues,
          aChildren.count == bChildren.count
        else { return false }
        for (key, child) in aChildren {
          guard let other = bChildren[key] else { return false }
          stack.append((child, other))
        }
      }
      return true
    }

    /// The value with the defaults put in wherever an optional attribute is
    /// missing or null.
    ///
    /// The result can have a different type from the value, and can still
    /// need a conversion to the final type. It reports no errors: where the
    /// value does not match the defaults, it applies none, and the
    /// conversion of the caller reports the error.
    ///
    /// A null or unknown value gets no defaults, but a null attribute in it
    /// does.
    public func applied(to value: CtyValue) -> CtyValue {
      applyStep(value).run()
    }

    private func applyStep(_ value: CtyValue) -> Trampoline<CtyValue> {
      .later { [self] in
        // Defaults do not replace a null or unknown value itself. They do
        // replace null children.
        if !value.isKnown || value.isNull {
          return .value(value)
        }

        if defaultValues.isEmpty && children.isEmpty {
          return .value(value)
        }

        let (value, marks) = value.unmarked()
        let type = value.type

        if type.isSetType || type.isListType || type.isTupleType {
          return applyAsSlice(value).map { values in
            if type.isSetType {
              if values.isEmpty {
                return CtyValue.emptySet(of: type.elementType).withMarks(marks)
              }
              if let converted = Defaults.unifyAsSlice(values),
                let set = try? CtyValue.set(converted)
              {
                return set.withMarks(marks)
              }
            } else if type.isListType {
              if values.isEmpty {
                return CtyValue.emptyList(of: type.elementType).withMarks(marks)
              }
              if let converted = Defaults.unifyAsSlice(values),
                let list = try? CtyValue.list(converted)
              {
                return list.withMarks(marks)
              }
            }
            return CtyValue.tuple(values).withMarks(marks)
          }
        }

        if type.isObjectType || type.isMapType {
          return applyAsMap(value).then { values in
            self.applyDefaultValues(values).map { values in
              if type.isMapType {
                if values.isEmpty {
                  return CtyValue.emptyMap(of: type.elementType).withMarks(marks)
                }
                if let converted = Defaults.unifyAsMap(values),
                  let map = try? CtyValue.map(converted)
                {
                  return map.withMarks(marks)
                }
              }
              return CtyValue.object(values).withMarks(marks)
            }
          }
        }

        return .value(value.withMarks(marks))
      }
    }

    /// The loop over ``defaultValues`` for an object or a map, in name order.
    /// The order does not change the result.
    private func applyDefaultValues(
      _ values: [String: CtyValue]
    ) -> Trampoline<[String: CtyValue]> {
      var values = values
      return Trampoline.forEach(defaultValues.sortedByUTF8()) { [self] key, defaultValue in

        let isSet = values[key].map { !$0.isNull } ?? false
        if !isSet {
          if let defaults = children[.attribute(key)] {
            // A default with its own defaults is not refined. Its
            // range is not read, so it can be marked.
            return defaults.applyStep(defaultValue).map {
              values[key] = $0
            }
          }
          values[key] = defaultValue
        }
        if !defaultValue.range.canBeNull, let value = values[key], value.type != .dynamic {
          values[key] = value.refinedAsNotNull()
        }
        return .done
      }.map { values }
    }

    private func applyAsSlice(_ value: CtyValue) -> Trampoline<[CtyValue]> {
      var result: [CtyValue] = []
      return Trampoline.forEach(value.arrayValue.enumerated()) { [self] index, element in
        if let childDefaults = child(index: index) {
          return childDefaults.applyStep(element).map {
            result.append($0)
          }
        }
        result.append(element)
        return .done
      }.map { result }
    }

    private func applyAsMap(_ value: CtyValue) -> Trampoline<[String: CtyValue]> {
      var result: [String: CtyValue] = [:]
      return Trampoline.forEach(value.dictionaryValue) { [self] key, element in
        if let childDefaults = child(key: key) {
          return childDefaults.applyStep(element).map {
            result[key] = $0
          }
        }
        result[key] = element
        return .done
      }.map { result }
    }

    // The value can have a type that does not match the defaults. Then a
    // lookup can find no child, and the conversion of the caller reports the
    // error.

    /// The defaults of the element at the index of a list, a set or a
    /// tuple.
    private func child(index: Int) -> Defaults? {
      if type.isTupleType {
        return children[.index(index)]
      }
      return children[.element]
    }

    /// The defaults of the element with the key of a map or an object.
    private func child(key: String) -> Defaults? {
      if type.isObjectType {
        return children[.attribute(key)]
      }
      return children[.element]
    }

    private static func unifyAsSlice(_ values: [CtyValue]) -> [CtyValue]? {
      guard let (_, conversions) = CtyType.unified(values.map(\.type), allowing: .valueDependent)
      else {
        return nil
      }
      var converted: [CtyValue] = []
      converted.reserveCapacity(values.count)
      for (index, conversion) in conversions.enumerated() {
        guard let conversion else {
          converted.append(values[index])
          continue
        }
        guard let value = try? conversion(values[index]) else { return nil }
        converted.append(value)
      }
      return converted
    }

    private static func unifyAsMap(_ values: [String: CtyValue]) -> [String: CtyValue]? {
      // The keys sort by their UTF-8 bytes.
      let entries = values.sortedByUTF8()
      guard
        let (_, conversions) = CtyType.unified(entries.map(\.value.type), allowing: .valueDependent)
      else { return nil }
      var converted: [String: CtyValue] = [:]
      for ((key, value), conversion) in zip(entries, conversions) {
        guard let conversion else {
          converted[key] = value
          continue
        }
        guard let value = try? conversion(value) else { return nil }
        converted[key] = value
      }
      return converted
    }
  }
}
