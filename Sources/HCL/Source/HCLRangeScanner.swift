/// A scanner that splits bytes into tokens with a split function and gives
/// the source range of each token.
///
/// For example, with ``splitLine(_:)`` it gives the range of each line of a
/// file, without the newline characters. The diagnostic text writer uses
/// this to print lines of source code.
///
/// Lines in the ranges count newline characters, and columns count grapheme
/// clusters, as the parsers do. A split function must split only at the
/// boundaries of grapheme clusters, or the ranges are wrong.
public struct HCLRangeScanner: Sequence, IteratorProtocol {
  /// A token of the source.
  public struct Element: Hashable, Sendable {
    /// The bytes of the token.
    public var bytes: ArraySlice<UInt8>

    /// The source range of the token.
    public var range: HCLRange
  }

  /// A function that finds the next token at the start of the bytes.
  ///
  /// It returns the number of bytes of the token, and the number of bytes to
  /// advance, which can be more, to skip a separator. It returns `nil` to
  /// stop the scan. The scanner always passes all of the remaining bytes.
  public typealias Splitter = (_ bytes: ArraySlice<UInt8>) -> (length: Int, advance: Int)?

  /// The position of the next byte to scan.
  public private(set) var position: HCLPosition

  private let filename: String
  private let source: [UInt8]
  private let split: Splitter

  /// A scanner of the bytes.
  ///
  /// - Parameters:
  ///   - bytes: The bytes of the file.
  ///   - filename: The name of the file, for the ranges.
  ///   - start: The position where the scan starts. Its byte offset is also
  ///     the offset in `bytes`.
  ///   - split: The function that finds each token. The default gives each
  ///     line.
  public init(
    _ bytes: [UInt8], filename: String, start: HCLPosition = .initial,
    split: @escaping Splitter = Self.splitLine
  ) {
    self.filename = filename
    self.source = bytes
    self.split = split
    self.position = start
  }

  /// The next token, or `nil` at the end of the bytes.
  public mutating func next() -> Element? {
    guard position.byte < source.count,
      let (tokenLength, advance) = split(source[position.byte...]), advance > 0
    else { return nil }
    let token = source[position.byte..<(position.byte + tokenLength)]
    let start = position
    var end = position
    var new = position

    // The bytes to advance over can include bytes after the token, which
    // the split function skips. Count clusters for columns and newlines for
    // lines. "\r\n" is one cluster, so it counts as one newline.
    let advanced = source[position.byte..<(position.byte + advance)]
    var counted = 0
    var offset = advanced.startIndex
    for length in UnicodeUtil.graphemeClusterLengths(advanced) {
      let first = advanced[offset]
      if first == UInt8(ascii: "\r") || first == UInt8(ascii: "\n") {
        new = new.nextLine(bytes: length)
      } else {
        new = new.advanced(bytes: length, columns: 1)
      }
      if counted < tokenLength {
        // The end of the range stops at the end of the token.
        end = new
      }
      counted += length
      offset += length
    }

    position = new
    return Element(
      bytes: token, range: HCLRange(filename: filename, start: start, end: end))
  }

  /// A split function that gives each line without its line ending: "\n"
  /// or "\r\n". The last line need not end with a newline.
  public static func splitLine(_ bytes: ArraySlice<UInt8>) -> (length: Int, advance: Int)? {
    let newline = bytes.firstIndex(of: UInt8(ascii: "\n"))
    var line = bytes[..<(newline ?? bytes.endIndex)]
    let advance = line.count + (newline == nil ? 0 : 1)
    if line.last == UInt8(ascii: "\r") {
      line.removeLast()
    }
    return (line.count, advance)
  }
}
