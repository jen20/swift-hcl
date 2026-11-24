import Cty
import HCL

extension HCLWrite {
  /// A sequence of tokens of native syntax source.
  ///
  /// The initializers and the static methods make the tokens of valid
  /// expressions, and a caller can put them together:
  ///
  /// ```swift
  /// // concat(var.names, ["a"])
  /// let tokens = HCLWrite.TokenSequence.call(
  ///   "concat",
  ///   .init(HCLTraversal("var", path: [.attribute("names")])),
  ///   try .init(literal: .tuple([.string("a")])))
  /// ```
  public struct TokenSequence: Hashable, Sendable {
    private var storage: [Token]

    /// A sequence with no tokens.
    public init() {
      storage = []
    }
  }
}

extension HCLWrite.TokenSequence: RandomAccessCollection, MutableCollection,
  RangeReplaceableCollection, ExpressibleByArrayLiteral
{
  public init(arrayLiteral elements: HCLWrite.Token...) {
    storage = elements
  }

  /// A sequence with the tokens.
  public init(_ tokens: some Sequence<HCLWrite.Token>) {
    storage = Array(tokens)
  }

  public var startIndex: Int { storage.startIndex }

  public var endIndex: Int { storage.endIndex }

  public subscript(position: Int) -> HCLWrite.Token {
    _read { yield storage[position] }
    _modify { yield &storage[position] }
  }

  public subscript(bounds: Range<Int>) -> ArraySlice<HCLWrite.Token> {
    get { storage[bounds] }
    set { storage[bounds] = newValue }
  }

  public mutating func replaceSubrange(
    _ subrange: Range<Int>, with newElements: some Collection<HCLWrite.Token>
  ) {
    storage.replaceSubrange(subrange, with: newElements)
  }

  public mutating func reserveCapacity(_ minimumCapacity: Int) {
    storage.reserveCapacity(minimumCapacity)
  }

  public mutating func append(_ token: HCLWrite.Token) {
    storage.append(token)
  }

  public mutating func append(contentsOf tokens: some Sequence<HCLWrite.Token>) {
    storage.append(contentsOf: tokens)
  }
}

extension HCLWrite.TokenSequence: CustomStringConvertible {
  /// The source of the tokens: the bytes of each token, after its spaces.
  public var bytes: [UInt8] {
    var result: [UInt8] = []
    for token in storage {
      if token.spacesBefore > 0 {
        result.append(contentsOf: repeatElement(UInt8(ascii: " "), count: token.spacesBefore))
      }
      result.append(contentsOf: token.bytes)
    }
    return result
  }

  /// The source of the tokens as text.
  public var description: String { String(decoding: bytes, as: UTF8.self) }

  /// The number of columns (grapheme clusters) that the tokens take. It has
  /// no meaning if the tokens have a newline or a single-line comment.
  public var columns: Int { HCLWrite.columns(of: storage[...]) }
}

extension HCLWrite {
  /// The number of columns of some of the tokens of a sequence.
  static func columns(of tokens: some Sequence<Token>) -> Int {
    tokens.reduce(0) { columns, token in
      // A space is always one column.
      columns + token.spacesBefore + UnicodeUtil.graphemeCount(token.bytes)
    }
  }
}
