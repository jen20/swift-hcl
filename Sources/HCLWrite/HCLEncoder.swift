// The field model of an `HCLCodable` type gives the content of each body
// as cty values. Encoding writes that content into the bodies. For nested
// blocks, it keeps a list of the bodies that it must still fill.

import Cty
import HCL

/// An object that encodes `HCLCodable` values as configuration. It is the
/// reverse of `HCLDecoder`.
///
/// ```swift
/// let source = try HCLEncoder().encode(service).description
/// ```
///
/// Each field writes what decoding reads from it:
///
/// - An attribute field writes the attribute, unless its value is `nil`. An
///   attribute with a default that is not `nil` writes null for `nil`,
///   which decodes as `nil`.
/// - A block field writes its blocks, with the label fields of each block
///   value as the labels.
/// - A remaining body field that holds a type or a dictionary writes its
///   content in its place.
///
/// These fields write nothing: an attribute field that holds an expression
/// or an `HCLAttribute`, a remaining body field that holds a body,
/// attributes or expressions, a body field, whose content the other fields
/// write, and a range field.
///
/// The order of `HCLDecodable.hclFields` gives the layout, with blank lines
/// between nested blocks of different types. Put the attribute fields before
/// the block fields to keep the attributes together. For more control over
/// the layout, use the ``HCLWrite`` API.
public struct HCLEncoder: Sendable {
  /// An encoder.
  public init() {}

  /// A new file with the attributes and blocks of the value.
  ///
  /// Label fields of the value write nothing. To write a block with labels,
  /// use ``encode(_:asBlock:)``.
  ///
  /// - Throws: An `HCLEncodingError` if a name is not valid or is not
  ///   unique, or if the native syntax has no literal for a value.
  public func encode(_ value: some HCLCodable) throws(HCLEncodingError) -> HCLWrite.File {
    let file = HCLWrite.File()
    try encode(value, into: file.body)
    return file
  }

  /// Replaces the content of the body with the attributes and blocks of the
  /// value. The body keeps its content if the method throws.
  ///
  /// - Throws: An `HCLEncodingError` if a name is not valid or is not
  ///   unique, or if the native syntax has no literal for a value.
  public func encode(
    _ value: some HCLCodable, into body: HCLWrite.Body
  ) throws(HCLEncodingError) {
    write(try HCLTyped.encodedContent(of: value), into: body)
  }

  /// A new block with the type name and the attributes and blocks of the
  /// value. The label fields of the value, in order, give the labels.
  ///
  /// - Throws: An `HCLEncodingError` if a name is not valid or is not
  ///   unique, or if the native syntax has no literal for a value.
  public func encode<T: HCLCodable>(
    _ value: T, asBlock type: String
  ) throws(HCLEncodingError) -> HCLWrite.Block {
    guard HCLSyntax.isValidIdentifier(type) else {
      throw HCLEncodingError(T.self, name: type, .invalidBlockTypeName)
    }
    let content = try HCLTyped.encodedContent(of: value)
    let block = HCLWrite.Block(type: type, labels: content.labels)
    write(content, into: block.body)
    return block
  }

  /// Replaces the content of the body with the encoded content.
  private func write(_ content: HCLTyped.EncodedContent, into body: HCLWrite.Body) {
    var pending: [(index: Int, body: HCLWrite.Body)] = [(0, body)]
    while let (index, body) = pending.popLast() {
      body.clear()
      var previousWasBlock = false
      for item in content.bodies[index] {
        switch item {
        case .attribute(let name, let value):
          if previousWasBlock {
            body.appendNewline()
            previousWasBlock = false
          }
          // The encoding checked the value.
          body.setAttribute(name, rawTokens: HCLWrite.TokenSequence(validLiteral: value))

        case .blocks(let blocks):
          // A field with no blocks writes nothing, so the layout is as if
          // it were not there.
          if blocks.isEmpty { continue }
          previousWasBlock = false
          for encoded in blocks {
            let block = HCLWrite.Block(type: encoded.type, labels: encoded.labels)
            if !previousWasBlock {
              body.appendNewline()
              previousWasBlock = true
            }
            body.append(block)
            pending.append((encoded.body, block.body))
          }
        }
      }
    }
  }
}
