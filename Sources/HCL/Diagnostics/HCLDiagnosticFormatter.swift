import Cty

/// A writer of diagnostics as text for a terminal with a monospaced font.
///
/// For each diagnostic it writes the severity and summary, the lines of
/// source code with the subject highlighted, the values of the variables
/// that the expression uses, and the detail.
///
/// ```swift
/// let writer = HCLDiagnosticTextWriter(files: parser.files, width: 78)
/// print(writer.text(for: diagnostics))
/// ```
///
/// Source bytes that are not valid UTF-8 become replacement characters.
public struct HCLDiagnosticTextWriter: Sendable {
  /// The files by name, whose bytes give the source code of the subjects.
  public var files: [String: HCLFile]

  /// The column at which to wrap the detail text, or `nil` to not wrap it.
  public var width: Int?

  /// Whether to color the text with VT100 escape sequences. Use it only for
  /// a terminal.
  public var usesColor: Bool

  /// A writer with the files.
  ///
  /// - Parameters:
  ///   - files: The files by name, whose bytes give the source code.
  ///   - width: The column at which to wrap the detail text, or `nil` to not
  ///     wrap it.
  ///   - usesColor: Whether to color the text for a terminal.
  public init(files: [String: HCLFile], width: Int? = nil, usesColor: Bool = false) {
    self.files = files
    self.width = width
    self.usesColor = usesColor
  }

  /// The diagnostics as text, in order.
  public func text(for diagnostics: some Sequence<HCLDiagnostic>) -> String {
    var text = ""
    write(contentsOf: diagnostics, to: &text)
    return text
  }

  /// Writes the diagnostics as text, in order.
  public func write(
    contentsOf diagnostics: some Sequence<HCLDiagnostic>, to output: inout some TextOutputStream
  ) {
    for diagnostic in diagnostics {
      write(diagnostic, to: &output)
    }
  }

  /// Writes the diagnostic as text.
  public func write(_ diagnostic: HCLDiagnostic, to output: inout some TextOutputStream) {
    var colorCode = ""
    var highlightCode = ""
    var resetCode = ""
    if usesColor {
      switch diagnostic.severity {
      case .error: colorCode = "\u{1b}[31m"
      case .warning: colorCode = "\u{1b}[33m"
      }
      resetCode = "\u{1b}[0m"
      highlightCode = "\u{1b}[1;4m"
    }

    let severity =
      switch diagnostic.severity {
      case .error: "Error"
      case .warning: "Warning"
      }

    output.write("\(colorCode)\(severity)\(resetCode): \(diagnostic.summary)\n\n")

    if let subject = diagnostic.subject {
      var snipRange = subject
      var highlightRange = snipRange
      if let context = diagnostic.context {
        // Show enough source code for the subject and the context.
        snipRange = snipRange.union(context)
      }
      // An empty range cannot be shown, so it becomes one character. That
      // can point past the end of a line or of the file, but it is good
      // enough for the checks below.
      if snipRange.isEmpty {
        snipRange = snipRange.widenedByOneCharacter()
      }
      if highlightRange.isEmpty {
        highlightRange = highlightRange.widenedByOneCharacter()
      }

      if let file = files[subject.filename] {
        let contextLine =
          file.body.contextDescription(at: subject.start.byte).map { ", in " + $0 } ?? ""
        output.write("  on \(subject.filename) line \(subject.start.line)\(contextLine):\n")

        let source = file.bytes
        for line in HCLRangeScanner(source, filename: subject.filename) {
          let lineRange = line.range
          if !lineRange.overlaps(snipRange) {
            continue
          }

          let (beforeRange, highlightedRange, afterRange) = lineRange.partition(
            around: highlightRange)
          let lineNumber = pad(lineRange.start.line, width: 4)
          if highlightedRange.isEmpty {
            output.write("\(lineNumber): \(decoded(line.bytes))\n")
          } else {
            let before = decoded(source.clamped(to: beforeRange))
            let highlighted = decoded(source.clamped(to: highlightedRange))
            let after = decoded(source.clamped(to: afterRange))
            output.write(
              "\(lineNumber): \(before)\(highlightCode)\(highlighted)\(resetCode)\(after)\n")
          }
        }

        output.write("\n")
      } else {
        output.write(
          "  on \(subject.filename) line \(subject.start.line):\n  (source code not available)\n\n")
      }

      if let expression = diagnostic.expression, let context = diagnostic.evaluationContext {
        writeVariables(of: expression, in: context, to: &output)
      }
    }

    if !diagnostic.detail.isEmpty {
      var detail = diagnostic.detail
      if let width {
        detail = wrapString(detail, limit: width)
      }
      output.write("\(detail)\n\n")
    }
  }

  /// Writes the values of the variables that the expression uses, which
  /// help when the same expression is evaluated in different scopes.
  private func writeVariables(
    of expression: any HCLExpression, in context: HCLEvaluationContext,
    to output: inout some TextOutputStream
  ) {
    let variables = expression.variables
    var statements: [String] = []
    var seen = Set<String>()
    for traversal in variables {
      if context.hidesVariable(traversal.rootName) { continue }
      let (value, diagnostics) = traversal.evaluate(in: context).pair
      if diagnostics.hasErrors {
        // Omit the variable if the evaluation of its traversal fails.
        continue
      }

      let traversalText = traversalString(traversal)
      if seen.contains(traversalText) {
        // A variable that is used more than once is shown once.
        continue
      }
      if !value.isKnown {
        // Nothing to say about it yet.
        continue
      } else if value.isNull {
        statements.append("\(traversalText) set to null")
      } else if value.isMarked {
        // It is not clear how to show a marked value, so it is skipped.
        continue
      } else {
        statements.append("\(traversalText) as \(valueString(value))")
      }
      seen.insert(traversalText)
    }

    // The sort is by bytes, so numeric indexes do not sort as numbers.
    statements.sort { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    for (i, statement) in statements.enumerated() {
      output.write(i == 0 ? "with " : "     ")
      output.write(statement)
      output.write(i == statements.count - 1 ? ".\n\n" : ",\n")
    }
  }

  /// The traversal as short text for the messages of diagnostics. It is not
  /// a full rendering.
  private func traversalString(_ traversal: HCLTraversal) -> String {
    var text = traversal.rootName
    for step in traversal.path {
      switch step {
      case .attribute(let name, _):
        text += "." + name
      case .index(let key, _):
        // A complex key gets a placeholder, to keep the text short.
        text += "[" + (key.type.isPrimitiveType ? valueString(key) : "...") + "]"
      case .splat:
        break
      }
    }
    return text
  }

  /// The value as short text for the messages of diagnostics. It is not a
  /// full rendering.
  private func valueString(_ value: CtyValue) -> String {
    let type = value.type
    if value.isNull { return "null" }
    // The caller filters these out, but this is a sensible text.
    if !value.isKnown { return "(not yet known)" }
    switch type.kind {
    case .bool:
      return value.boolValue ? "true" : "false"
    case .number:
      return value.numberText(.general, digits: 10)
    case .string:
      // Not every escape sequence here is one of HCL, but the text is close
      // enough.
      return quoteString(value.stringValue)
    case .list, .set, .map, .tuple:
      let count = value.elementCount
      switch count {
      case 0: return "empty " + type.friendlyName
      case 1: return type.friendlyName + " with 1 element"
      default: return "\(type.friendlyName) with \(count) elements"
      }
    case .object(let object):
      let names = object.attributeNames
      switch names.count {
      case 0: return "object with no attributes"
      case 1: return "object with 1 attribute \(quoteString(names[0]))"
      default: return "object with \(names.count) attributes"
      }
    case .dynamic, .capsule:
      return type.friendlyName
    }
  }
}

/// The bytes as text.
private func decoded(_ bytes: some Collection<UInt8>) -> String {
  String(decoding: bytes, as: UTF8.self)
}

/// The number, right aligned in the width, with spaces before it.
private func pad(_ number: Int, width: Int) -> String {
  let text = String(number)
  return String(repeating: " ", count: max(0, width - text.count)) + text
}

extension HCLRange {
  /// The range with its end one byte and one column later.
  fileprivate func widenedByOneCharacter() -> HCLRange {
    HCLRange(filename: filename, start: start, end: end.advanced(bytes: 1, columns: 1))
  }
}
