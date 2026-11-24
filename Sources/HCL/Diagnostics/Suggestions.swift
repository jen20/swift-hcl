import Cty

/// The first of the names that is close to the given name, or `nil` if none
/// is close.
func closeName(to given: String, in names: [String]) -> String? {
  names.first { levenshteinDistance(given, $0) < 3 }
}

/// The question at the end of a message about an unknown name, with a space
/// before it, or `nil` if no known name is close.
func didYouMean(_ given: String, in names: [String]) -> String? {
  closeName(to: given, in: names).map { " Did you mean \(quoteString($0))?" }
}

/// The number of insertions, deletions and substitutions of code points
/// that turn one string into the other.
func levenshteinDistance(_ a: String, _ b: String) -> Int {
  let a = Array(a.unicodeScalars)
  let b = Array(b.unicodeScalars)
  if a.isEmpty { return b.count }
  if b.isEmpty { return a.count }
  var previous = Array(0...b.count)
  var current = [Int](repeating: 0, count: b.count + 1)
  for i in 1...a.count {
    current[0] = i
    for j in 1...b.count {
      let substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)
      current[j] = min(previous[j] + 1, current[j - 1] + 1, substitution)
    }
    swap(&previous, &current)
  }
  return previous[b.count]
}
