/// A cty value: one datum, which always has a type and can be known,
/// unknown or null.
///
/// Values are immutable. Operations on values stay within the type system
/// and return values. Accessors such as ``stringValue`` require a known,
/// non-null, unmarked value of the expected type. When reading a value
/// supplied by a caller or configuration file, use a throwing accessor
/// such as ``asString()``.
///
/// `==` is raw equality: the values are exactly the same, including null
/// and unknown values. It does not follow the cty rules for equality.
public struct CtyValue: Sendable {
  /// The content of a value.
  package enum Storage: Sendable {
    case null
    case unknown(Unknown)
    case bool(Bool)
    /// A number. The identity marks the storage of ``CtyValue/zero``,
    /// ``CtyValue/positiveInfinity`` and ``CtyValue/negativeInfinity``,
    /// which some operations treat apart from other equal numbers. Copies
    /// of those values keep it, and no operation makes it.
    case number(BigNumber.Float, identity: NumberIdentity? = nil)
    case string(String)
    /// The elements of a list, map, set, tuple or object. The values have
    /// no type of their own: the type of the collection or structure gives
    /// it.
    case compound(ValueNode)
    case capsule(CapsuleBox)
    /// A value with marks: its storage, which is never marked, and its
    /// marks, which are never empty.
    indirect case marked(Storage, CtyValueMarks)
  }

  /// The number values that some operations compare by identity, not by value.
  package enum NumberIdentity: Sendable {
    case zero
    case positiveInfinity
    case negativeInfinity
  }

  /// The type of the value.
  public let type: CtyType

  package let storage: Storage

  init(type: CtyType, storage: Storage) {
    self.type = type
    self.storage = storage
  }

  /// Whether the value is ``zero``, ``positiveInfinity`` or
  /// ``negativeInfinity`` itself, or a copy of it, and the other value is
  /// the same one. A marked value is not identical.
  package func isIdentical(to other: CtyValue) -> Bool {
    guard case .number(_, let identity?) = storage,
      case .number(_, let otherIdentity?) = other.storage
    else { return false }
    return identity == otherIdentity
  }

  /// Whether the value is ``positiveInfinity`` or ``negativeInfinity``
  /// itself, or a copy of one of them.
  package var isIdenticalToAnInfinity: Bool {
    isIdentical(to: .positiveInfinity) || isIdentical(to: .negativeInfinity)
  }

  /// Whether the value is known (that is, not an unknown value).
  ///
  /// Unknown values only originate from code that constructs one explicitly
  /// or from operations on another unknown value. If an application never
  /// introduces unknown values, it will never encounter them.
  public var isKnown: Bool {
    switch storage {
    case .unknown, .marked(.unknown, _): false
    default: true
    }
  }

  /// Whether the value is null.
  ///
  /// A value of any type can be null, but operating on a null value triggers
  /// a precondition failure. No operation produces a null value on its own,
  /// so an application that never creates one will never encounter one.
  public var isNull: Bool {
    switch storage {
    case .null, .marked(.null, _): true
    default: false
    }
  }

  /// Whether the value is known and, if it is a collection or a structure,
  /// every value in it is known, at any depth.
  public var isWhollyKnown: Bool {
    var stack = [self]
    while let marked = stack.popLast() {
      let value = marked.unmarked().value
      if !value.isKnown { return false }
      if value.isNull { continue }
      if value.canIterateElements {
        stack.append(contentsOf: value.elements.lazy.map(\.value))
      }
    }
    return true
  }

  /// Whether the type of the value is known: the value is not an unknown
  /// value of the dynamic type, and has no such value in it.
  public var hasWhollyKnownType: Bool {
    var stack = [self]
    while let value = stack.popLast() {
      // A null value of the dynamic type has a known type.
      if value.isNull { continue }
      if !value.isKnown && value.type == .dynamic { return false }
      if value.canIterateElements {
        // The type of an unknown value says what can be in it.
        if !value.isKnown {
          if value.type.hasDynamicTypes { return false }
          continue
        }
        stack.append(contentsOf: value.elements.lazy.map(\.value))
      }
    }
    return true
  }
}

/// The node of a compound value: the elements of a list, map, set, tuple
/// or object.
///
/// It is a class so that a recursive value can hold it, and its children can be
/// in release slots.
package final class ValueNode: Sendable {
  enum Content {
    /// The elements of a list or a tuple.
    case elements([CtyValue.Storage])
    /// The elements of a map or the attributes of an object, by key.
    case attributes([String: CtyValue.Storage])
    /// The elements of a set.
    case set(CtySet.Set<CtyValue.Storage>)
  }

  var content: Content { contentSlot.value }

  /// The storage of ``content``, whose release does not recurse.
  private let contentSlot: ReleaseSlot<Content>

  init(_ content: Content) {
    self.contentSlot = ReleaseSlot(content)
  }
}

/// The encapsulated value of a capsule value. Its identity is the identity
/// of the value when the encapsulated value has none.
///
/// It is a class because its identity is the identity of a capsule value.
package final class CapsuleBox: Sendable {
  package let value: any Sendable

  init(_ value: any Sendable) {
    self.value = value
  }
}
