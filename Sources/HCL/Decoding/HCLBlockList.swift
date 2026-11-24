// A list of blocks for a type that contains a list of itself. The Swift
// runtime releases a nested `Array` with one function call for each level,
// so a decoded value as deep as its input can overflow the stack when it
// is released. `HCLBlockList` keeps its elements in a `ReleaseSlot`
// instead, so its release does not recurse.

import Cty

/// A list of values whose release does not recurse, for a type that
/// contains a list of itself.
///
/// Use it in place of an array for a block field whose type contains
/// itself:
///
/// ```swift
/// struct Module: HCLDecodable {
///   let name: String
///   let modules: HCLBlockList<Module>
///
///   static var hclFields: [HCLField<Self>] {
///     [.label("name", \.name), .block("module", \.modules)]
///   }
///
///   init(from fields: HCLDecodedFields<Self>) {
///     name = fields[\.name]
///     modules = fields[\.modules]
///   }
/// }
/// ```
///
/// A value of such a type nests as deep as its input. The Swift runtime
/// releases a nested array with one function call for each level, on the
/// system stack, so the release of a value that is nested thousands of
/// levels deep can crash the program with a stack overflow. An
/// `HCLBlockList` releases its elements from a queue on the heap, so its
/// release takes the same stack at any depth.
///
/// ``HCLDecoder`` sets no
/// default depth limit for a type that contains itself only through an
/// `HCLBlockList`.
///
/// The list is a value type, like `Array`. Its storage never changes, so
/// that lists can share it between tasks: each change to a list copies
/// its elements into new storage.
public struct HCLBlockList<Element> {
  /// The storage of the elements, or `nil` for an empty list, so that an
  /// empty list needs no allocation.
  private var storage: Storage?

  /// Makes an empty list.
  public init() {
    storage = nil
  }

  /// Makes a list of the elements of a sequence.
  public init<S: Sequence>(_ elements: S) where S.Element == Element {
    let array = Array(elements)
    storage = array.isEmpty ? nil : Storage(array)
  }

  /// The elements, or an empty array.
  private var elements: [Element] {
    storage?.elements ?? []
  }

  /// Changes the elements in a copy, and puts the copy in new storage.
  private mutating func modify<Result>(
    _ body: (inout [Element]) throws -> Result
  ) rethrows -> Result {
    var elements = self.elements
    defer { storage = elements.isEmpty ? nil : Storage(elements) }
    return try body(&elements)
  }

  /// The heap storage of the elements, which never changes.
  ///
  /// It is a class so that the elements can be in a release slot, and a copy of
  /// the list shares them.
  fileprivate final class Storage {
    var elements: [Element] { slot.value }

    /// The storage of ``elements``, whose release does not recurse.
    private let slot: ReleaseSlot<[Element]>

    init(_ elements: [Element]) {
      slot = ReleaseSlot(elements)
    }
  }
}

extension HCLBlockList: RandomAccessCollection, MutableCollection {
  /// The position of the first element. It is always 0.
  public var startIndex: Int { 0 }

  /// The position one past the last element: the number of elements.
  public var endIndex: Int { storage?.elements.count ?? 0 }

  /// The element at a position.
  ///
  /// The position must be valid. A change first copies the elements if
  /// another list shares them.
  public subscript(position: Int) -> Element {
    get { elements[position] }
    set { modify { $0[position] = newValue } }
  }
}

extension HCLBlockList: RangeReplaceableCollection {
  /// Replaces the elements in a range with the elements of a collection.
  public mutating func replaceSubrange<C: Collection>(
    _ subrange: Range<Int>, with newElements: C
  ) where C.Element == Element {
    modify { $0.replaceSubrange(subrange, with: newElements) }
  }
}

extension HCLBlockList: ExpressibleByArrayLiteral {
  /// Makes a list of the elements of an array literal.
  public init(arrayLiteral elements: Element...) {
    self.init(elements)
  }
}

extension HCLBlockList: Equatable where Element: Equatable {
  /// Returns `true` if the two lists contain equal elements in the same
  /// order.
  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.storage === rhs.storage || lhs.elements == rhs.elements
  }
}

extension HCLBlockList: Hashable where Element: Hashable {
  /// Hashes the elements in order.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(elements)
  }
}

extension HCLBlockList: Encodable where Element: Encodable {
  /// Encodes the elements as an array.
  public func encode(to encoder: any Encoder) throws {
    try elements.encode(to: encoder)
  }
}

extension HCLBlockList: Decodable where Element: Decodable {
  /// Decodes the elements from an array.
  public init(from decoder: any Decoder) throws {
    self.init(try [Element](from: decoder))
  }
}

extension HCLBlockList: CustomStringConvertible, CustomDebugStringConvertible {
  /// A text form of the elements, the same as the text form of an array.
  public var description: String { elements.description }

  /// A debug text form of the elements, the same as the debug text form of
  /// an array.
  public var debugDescription: String { elements.debugDescription }
}

extension HCLBlockList: Sendable where Element: Sendable {}

extension HCLBlockList.Storage: Sendable where Element: Sendable {}
