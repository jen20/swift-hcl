extension CtySet.Set: Sequence {
  /// An iterator over the values of a set, in the order of ``values``.
  typealias Iterator = IndexingIterator<[Element]>

  /// An iterator over the values, in the order of ``values``.
  func makeIterator() -> Iterator {
    values.makeIterator()
  }

  /// The number of values.
  var underestimatedCount: Int {
    count
  }
}
