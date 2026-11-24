// The text operations of the string functions. They work on UTF-8 bytes and
extension String {
  /// The string with each occurrence of the old bytes replaced. Empty old
  /// text matches at the start and after each scalar.
  func replacingUTF8(_ old: String, with new: String) -> String {
    if old.isEmpty { return unicodeScalars.reduce(into: new) { $0 += String($1) + new } }
    return String(
      decoding: Array(utf8).replacing(Array(old.utf8), with: Array(new.utf8)), as: UTF8.self)
  }
}
