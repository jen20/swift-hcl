/// A position in a source file: the start of a character, as a line, a
/// column and a byte offset.
public struct HCLPosition: Hashable, Comparable, Codable, Sendable {
  /// The line, counted from 1. Each newline starts a new line.
  public var line: Int

  /// The column, counted from 1, in grapheme clusters, so that a letter
  /// with a combining mark counts as one column.
  public var column: Int

  /// The offset of the first byte of the character in the UTF-8 of the
  /// file, counted from 0.
  public var byte: Int

  /// A position from its line, column and byte offset.
  public init(line: Int, column: Int, byte: Int) {
    self.line = line
    self.column = column
    self.byte = byte
  }

  /// Whether the first position comes before the second in a file. The byte
  /// offsets decide, then the lines and the columns.
  public static func < (lhs: HCLPosition, rhs: HCLPosition) -> Bool {
    (lhs.byte, lhs.line, lhs.column) < (rhs.byte, rhs.line, rhs.column)
  }

  /// The position of the start of a file: line 1, column 1, byte 0.
  public static let initial = HCLPosition(line: 1, column: 1, byte: 0)

  /// The position in ``HCLRange/unknown``. Lines count from 1, so line 0 is
  /// not a place in a file.
  static let unknown = HCLPosition(line: 0, column: 0, byte: 0)
}

extension HCLPosition {
  /// The position the given number of bytes and columns later on the same
  /// line.
  func advanced(bytes: Int, columns: Int) -> HCLPosition {
    HCLPosition(line: line, column: column + columns, byte: byte + bytes)
  }

  /// The position at the start of the next line, the given number of bytes
  /// later.
  func nextLine(bytes: Int) -> HCLPosition {
    HCLPosition(line: line + 1, column: 1, byte: byte + bytes)
  }
}

/// A source range: the characters between two positions in one source file.
/// The start is inclusive and the end is exclusive.
public struct HCLRange: Hashable, Codable, Sendable, CustomStringConvertible {
  /// The name of the file that the positions point into.
  public var filename: String

  /// The first position in the range.
  public var start: HCLPosition

  /// The position just after the range.
  public var end: HCLPosition

  /// A range from its file name and its positions.
  public init(filename: String = "", start: HCLPosition, end: HCLPosition) {
    self.filename = filename
    self.start = start
    self.end = end
  }

  /// A range for an unknown place in the file with the given name. The name
  /// can also say where something without a file comes from.
  public init(filename: String) {
    self.init(filename: filename, start: .unknown, end: .unknown)
  }

  /// The range of something that does not come from a source file, such as a
  /// syntax node that a program makes. Its ``isUnknown`` is `true`.
  public static let unknown = HCLRange(filename: "")

  /// Whether the range does not say which lines it covers.
  public var isUnknown: Bool { start.line == 0 }

  /// The range from the start of this range to the end of another.
  ///
  /// The result has no meaning if the ranges are in different files, or if
  /// the other range comes before this one.
  public func extended(to other: HCLRange) -> HCLRange {
    HCLRange(filename: filename, start: start, end: other.end)
  }

  /// The range that covers both ranges and anything between them. An empty
  /// range is ignored. The result is empty if both ranges are empty.
  ///
  /// The result has no meaning if the ranges are in different files.
  public func union(_ other: HCLRange) -> HCLRange {
    if isEmpty { return other }
    if other.isEmpty { return self }
    return HCLRange(
      filename: filename,
      start: start.byte < other.start.byte ? start : other.start,
      end: end.byte > other.end.byte ? end : other.end)
  }

  /// Whether the range contains the position. The byte offsets decide.
  public func contains(_ pos: HCLPosition) -> Bool {
    contains(offset: pos.byte)
  }

  /// Whether the range contains the byte offset.
  public func contains(offset: Int) -> Bool {
    offset >= start.byte && offset < end.byte
  }

  /// A short text of the range, such as `main.hcl:1,3-5` or
  /// `main.hcl:1,3-2,5`. The text of an unknown range is the name of the
  /// file, or `unknown location` if it has no name.
  public var description: String {
    if isUnknown {
      return filename.isEmpty ? "unknown location" : filename
    }
    if start.line == end.line {
      return "\(filename):\(start.line),\(start.column)-\(end.column)"
    }
    return "\(filename):\(start.line),\(start.column)-\(end.line),\(end.column)"
  }

  /// Whether the range covers no characters.
  public var isEmpty: Bool {
    start.byte == end.byte
  }

  /// Whether the two ranges share any characters or touch each other.
  ///
  /// A range touches another one if it ends at the offset where the other
  /// one starts. An empty range overlaps no range.
  public func overlaps(_ other: HCLRange) -> Bool {
    if filename != other.filename || isEmpty || other.isEmpty { return false }
    return contains(offset: other.start.byte) || contains(offset: other.end.byte)
      || other.contains(offset: start.byte) || other.contains(offset: end.byte)
  }

  /// The part of this range that the other range also covers, or `nil` if
  /// the ranges do not overlap.
  public func intersection(_ other: HCLRange) -> HCLRange? {
    guard overlaps(other) else { return nil }
    let newStart = start.byte > other.start.byte ? start : other.start
    let newEnd = end.byte < other.end.byte ? end : other.end
    return HCLRange(filename: filename, start: newStart, end: newEnd)
  }

  /// This range in three parts: the part before its overlap with the other
  /// range, the overlap, and the part after the overlap. If the ranges do
  /// not overlap, all three parts are empty.
  func partition(
    around other: HCLRange
  ) -> (before: HCLRange, overlap: HCLRange, after: HCLRange) {
    guard let overlap = intersection(other) else {
      let empty = HCLRange(filename: filename, start: start, end: start)
      return (empty, empty, empty)
    }
    let before = HCLRange(filename: filename, start: start, end: overlap.start)
    let after = HCLRange(filename: filename, start: overlap.end, end: end)
    return (before, overlap, after)
  }
}

extension [UInt8] {
  /// The bytes of a range of a source file, where the array is the source of
  /// the file, or `nil` if the range is not inside the bytes.
  public subscript(range: HCLRange) -> ArraySlice<UInt8>? {
    let (start, end) = (range.start.byte, range.end.byte)
    guard start >= 0, start <= end, end <= count else { return nil }
    return self[start..<end]
  }

  /// The bytes of the part of a range that is inside the array.
  func clamped(to range: HCLRange) -> ArraySlice<UInt8> {
    let lower = Swift.min(Swift.max(range.start.byte, 0), count)
    let upper = Swift.min(Swift.max(range.end.byte, lower), count)
    return self[lower..<upper]
  }
}
