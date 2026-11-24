import Foundation

extension CtyJSON {
  /// One step of the encoder.
  private enum EncodingTask {
    /// Write a value that conforms to the type.
    case value(CtyValue, CtyType)
    case text(String)
    case bytes([UInt8])
    case pushStep(CtyPathStep)
    case popStep
    /// The end of the value in a dynamic wrapper.
    case endDynamic
  }

  /// Writes a value that conforms to the type. It uses a stack, not
  /// recursion.
  static func encode(_ value: CtyValue, _ type: CtyType) throws -> [UInt8] {
    var out: [UInt8] = []
    var path = CtyPath()
    // The length of the path of each dynamic wrapper that is open. An
    // error in the value of each one is wrapped.
    var dynamicDepths: [Int] = []
    var work: [EncodingTask] = [.value(value, type)]
    do {
      while let item = work.popLast() {
        switch item {
        case .text(let text): out.append(contentsOf: text.utf8)
        case .bytes(let bytes): out.append(contentsOf: bytes)
        case .pushStep(let step): path.append(step)
        case .popStep: path.removeLast()
        case .endDynamic: dynamicDepths.removeLast()
        case .value(let value, let type):
          try encodeOne(
            value, type, path: path, out: &out, work: &work, dynamicDepths: &dynamicDepths)
        }
      }
    } catch {
      var error: any Error = error
      for depth in dynamicDepths.reversed() {
        let message = (error as? CtyPathError)?.message ?? "\(error)"
        error = CtyPathError(
          path: CtyPath(Array(path.steps.prefix(depth))),
          message: "failed to serialize value: \(message)")
      }
      throw error
    }
    return out
  }

  /// Writes the part of one value that comes before its elements, and adds
  /// the work for its elements.
  private static func encodeOne(
    _ value: CtyValue, _ type: CtyType, path: CtyPath, out: inout [UInt8],
    work: inout [EncodingTask], dynamicDepths: inout [Int]
  ) throws {
    if value.isMarked {
      throw CtyPathError(path: path, message: "value has marks, so it cannot be serialized as JSON")
    }
    if !value.isKnown {
      throw CtyPathError(path: path, message: "value is not known")
    }

    // If the value is decoded as the dynamic type, then it needs its
    // type to get back its real type.
    if type == .dynamic && value.type != .dynamic {
      let typeJSON: [UInt8]
      do {
        typeJSON = try value.type.jsonEncoded()
      } catch {
        throw CtyPathError(path: path, message: "failed to serialize type: \(error)")
      }
      out.append(contentsOf: #"{"value":"#.utf8)
      dynamicDepths.append(path.count)
      work.append(.endDynamic)
      work.append(.text("}"))
      work.append(.bytes(typeJSON))
      work.append(.text(#","type":"#))
      work.append(.value(value, value.type))
      return
    }

    if value.isNull {
      out.append(contentsOf: "null".utf8)
      return
    }

    switch type.storage {
    case .primitive(.string):
      jsonAppendQuoted(value.stringValue, to: &out)
    case .primitive(.number):
      if value == .positiveInfinity || value == .negativeInfinity {
        throw CtyPathError(path: path, message: "cannot serialize infinity as JSON")
      }
      out.append(contentsOf: value.decimalString.utf8)
    case .primitive(.bool):
      out.append(contentsOf: (value.boolValue ? "true" : "false").utf8)
    case .list(let node), .set(let node):
      out.append(UInt8(ascii: "["))
      var items: [EncodingTask] = []
      for (index, (key, element)) in value.elements.enumerated() {
        if index > 0 { items.append(.text(",")) }
        items.append(.pushStep(.index(key)))
        items.append(.value(element, node.types[0]))
        items.append(.popStep)
      }
      items.append(.text("]"))
      work.append(contentsOf: items.reversed())
    case .map(let node):
      out.append(UInt8(ascii: "{"))
      var items: [EncodingTask] = []
      for (index, (key, element)) in value.elements.enumerated() {
        if index > 0 { items.append(.text(",")) }
        items.append(.pushStep(.index(key)))
        var name: [UInt8] = []
        jsonAppendQuoted(key.stringValue, to: &name)
        name.append(UInt8(ascii: ":"))
        items.append(.bytes(name))
        items.append(.value(element, node.types[0]))
        items.append(.popStep)
      }
      items.append(.text("}"))
      work.append(contentsOf: items.reversed())
    case .tuple(let node):
      out.append(UInt8(ascii: "["))
      var items: [EncodingTask] = []
      for (index, (key, element)) in value.elements.enumerated() {
        if index > 0 { items.append(.text(",")) }
        items.append(.pushStep(.index(key)))
        items.append(.value(element, node.types[index]))
        items.append(.popStep)
      }
      items.append(.text("]"))
      work.append(contentsOf: items.reversed())
    case .object(let node):
      out.append(UInt8(ascii: "{"))
      var items: [EncodingTask] = []
      for (index, name) in node.attributeNames.enumerated() {
        if index > 0 { items.append(.text(",")) }
        items.append(.pushStep(.attribute(name)))
        var quoted: [UInt8] = []
        jsonAppendQuoted(name, to: &quoted)
        quoted.append(UInt8(ascii: ":"))
        items.append(.bytes(quoted))
        items.append(.value(value.attribute(named: name), node.types[index]))
        items.append(.popStep)
      }
      items.append(.text("}"))
      work.append(contentsOf: items.reversed())
    case .capsule:
      let raw = value.encapsulatedValue
      guard let encodable = raw as? any Encodable else {
        throw CtyPathError(
          path: path,
          message: "cannot encode a capsule of \(Swift.type(of: raw)), because it is not Encodable")
      }
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
      do {
        out.append(contentsOf: try encoder.encode(encodable))
      } catch {
        throw CtyPathError(path: path, error)
      }
    case .dynamic:
      // Should never happen.
      throw CtyPathError(path: path, message: "cannot JSON-serialize \(type.friendlyName)")
    }
  }
}
