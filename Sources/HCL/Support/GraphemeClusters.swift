// The grapheme clusters are those of Swift `Character`, whose Unicode
// version can differ from that of Go HCL.

/// Grapheme cluster helpers for columns in source ranges.
package enum UnicodeUtil {
  /// The length in bytes of each grapheme cluster in the UTF-8 bytes, in
  /// order.
  ///
  /// This reads a byte sequence with the shape of UTF-8, a lead
  /// byte and its continuation bytes, as one character even if it is not
  /// valid UTF-8, such as an overlong encoding or a surrogate. Such a
  /// character is in a cluster as any other character is, so a combining
  /// mark after it joins its cluster. Any other byte that is not valid UTF-8
  /// is a cluster of its own.
  static func graphemeClusterLengths(_ bytes: some Collection<UInt8>) -> [Int] {
    let bytes = Array(bytes)
    var lengths: [Int] = []
    // The characters since the last lone byte, with the byte length of
    // each. A character that is not valid UTF-8 is U+FFFD in `run`, which
    // has the same cluster rules.
    var run = String.UnicodeScalarView()
    var runLengths: [Int] = []

    func flush() {
      guard !run.isEmpty else { return }
      var index = 0
      for character in String(run) {
        let count = character.unicodeScalars.count
        lengths.append(runLengths[index..<(index + count)].reduce(0, +))
        index += count
      }
      run = String.UnicodeScalarView()
      runLengths = []
    }

    var position = 0
    while position < bytes.count {
      let length = shapeLength(bytes, position)
      guard length > 0 else {
        flush()
        lengths.append(1)
        position += 1
        continue
      }
      let sequence = bytes[position..<(position + length)]
      var iterator = sequence.makeIterator()
      var parser = Unicode.UTF8.ForwardParser()
      if case .valid(let encoded) = parser.parseScalar(from: &iterator), encoded.count == length {
        run.append(Unicode.UTF8.decode(encoded))
      } else {
        run.append("\u{FFFD}")
      }
      runLengths.append(length)
      position += length
    }
    flush()
    return lengths
  }

  /// The length of the sequence at `position` if it has the shape of a
  /// UTF-8 character, else 0.
  private static func shapeLength(_ bytes: [UInt8], _ position: Int) -> Int {
    let length: Int
    switch bytes[position] {
    case 0x00...0x7F: return 1
    case 0xC0...0xDF: length = 2
    case 0xE0...0xEF: length = 3
    case 0xF0...0xF7: length = 4
    default: return 0
    }
    guard position + length <= bytes.count else { return 0 }
    for index in (position + 1)..<(position + length) where bytes[index] & 0xC0 != 0x80 {
      return 0
    }
    return length
  }

  /// The number of grapheme clusters in the UTF-8 bytes.
  package static func graphemeCount(_ bytes: some Collection<UInt8>) -> Int {
    graphemeClusterLengths(bytes).count
  }
}
