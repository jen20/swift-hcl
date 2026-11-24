import Cty

extension MessagePack {
  /// The bytes of a wholly unknown value: an extension of type zero with
  /// one zero byte, the most compact extension.
  ///
  /// A refined unknown value has another encoding. See
  /// ``encodeUnknownValue(_:_:)``.
  static let unknownValueBytes: [UInt8] = [0xd4, 0, 0]

  /// The extension type of an unknown value with refinements.
  static let unknownWithRefinementsExtension: Int8 = 0x0c

  /// The keys of the refinement map.
  enum RefinementKey: Int64 {
    case nullness = 1
    case stringPrefix = 2
    case numberMin = 3
    case numberMax = 4
    case lengthMin = 5
    case lengthMax = 6
  }

  /// Writes an unknown value with the refinements of its range.
  static func encodeUnknownValue(_ range: CtyValueRange, _ writer: inout MessagePackWriter) {
    let type = range.type
    if type == .dynamic {
      // An unknown value of the dynamic type never has refinements.
      writer.writeRaw(unknownValueBytes)
      return
    }

    var refinements = MessagePackWriter()
    var count = 0

    if !range.canBeNull {
      count += 1
      refinements.encodeInt(RefinementKey.nullness.rawValue)
      refinements.encodeBool(false)
    }
    switch type {
    case .number:
      // A known number with no marks encodes without error.
      func encode(_ bound: CtyValueRange.Bound, _ key: RefinementKey) {
        let parts: [CtyValue]
        switch bound {
        case .unbounded: return
        case .inclusive(let value): parts = [value, .true]
        case .exclusive(let value): parts = [value, .false]
        }
        count += 1
        refinements.encodeInt(key.rawValue)
        try? MessagePack.encode(.tuple(parts), .tuple([.number, .bool]), path: [], &refinements)
      }
      encode(range.lowerBound, .numberMin)
      encode(range.upperBound, .numberMax)
    case .string:
      if var prefix = range.stringPrefix {
        // Truncate the prefix, so that the refinements stay inside the
        // size that the decoder accepts.
        let maxPrefixLength = 256
        if prefix.utf8.count > maxPrefixLength {
          // The cut is at a byte, which can split a character. The
          // split bytes become U+FFFD, which safeKnownPrefix removes.
          prefix = String(decoding: prefix.utf8.prefix(maxPrefixLength - 1), as: UTF8.self)
          prefix = CtyValue.safeKnownPrefix(of: prefix)
        }
        count += 1
        refinements.encodeInt(RefinementKey.stringPrefix.rawValue)
        refinements.encodeString(prefix)
      }
    case _ where type.isCollectionType:
      if range.minimumLength != 0 {
        count += 1
        refinements.encodeInt(RefinementKey.lengthMin.rawValue)
        refinements.encodeInt(Int64(range.minimumLength))
      }
      if let upper = range.maximumLength {
        count += 1
        refinements.encodeInt(RefinementKey.lengthMax.rawValue)
        refinements.encodeInt(Int64(upper))
      }
    default:
      break
    }

    if count == 0 {
      // With no refinements, use the compact encoding.
      writer.writeRaw(unknownValueBytes)
      return
    }

    // With refinements, the payload of the extension is a map of them.
    var header = MessagePackWriter()
    header.encodeMapLength(count)
    writer.encodeExtHeader(
      type: unknownWithRefinementsExtension, length: header.bytes.count + refinements.bytes.count)
    writer.writeRaw(header.bytes)
    writer.writeRaw(refinements.bytes)
  }

  /// Reads an unknown value of the type, with the refinements in its
  /// extension.
  static func decodeUnknownValue(
    _ reader: inout MessagePackReader, _ type: CtyType, path: @autoclosure () -> CtyPath
  ) throws(CtyPathError) -> CtyValue {
    func failure(_ message: String) -> CtyPathError {
      CtyPathError(path: path(), message: message)
    }
    func bodyFailure(_ message: String) -> CtyPathError {
      failure("failed to decode msgpack extension body: \(message)")
    }

    // The next item is an extension. It has no body or one byte for a
    // wholly unknown value, or a map of type-specific refinements.
    let extensionType: Int8
    let length: Int
    do {
      (extensionType, length) = try reader.decodeExtHeader()
    } catch {
      throw failure("extension code is required for unknown value")
    }

    if length <= 1 {
      // An encoding of no body is one byte longer than an encoding of one
      // byte, so the encoder writes one zero byte for a wholly unknown
      // value.
      if length > 0 {
        do {
          _ = try reader.read(length)
        } catch {
          throw failure("failed to read msgpack extension body: \(error)")
        }
      }
      return .unknown(type)
    }

    if extensionType != unknownWithRefinementsExtension {
      // A body needs this extension type too, as a sign that it is a map of
      // refinements.
      let code =
        extensionType < 0
        ? "-" + hex2(UInt8(-Int(extensionType))) : hex2(UInt8(extensionType))
      throw failure("unsupported extension type 0x\(code) with len \(length)")
    }

    if length > 1024 {
      // A description of refinements larger than 1 KiB is unreasonable,
      // and could be an attempt to make the decoder allocate a lot of
      // memory.
      throw failure("oversize unknown value refinement")
    }

    let body: ArraySlice<UInt8>
    do {
      body = try reader.read(length)
    } catch {
      throw failure("failed to read msgpack extension body: \(error)")
    }

    var refinementReader = MessagePackReader(Array(body))
    let entryCount: Int
    do {
      entryCount = try refinementReader.decodeMapLength() ?? 0
    } catch {
      throw bodyFailure("not a map")
    }

    if type == .dynamic {
      // Ignore refinements of the dynamic type, so that the format
      // can allow them later.
      return .unknown(type)
    }

    var added = CtyRefinements(of: .unknown(type))
    var index = 0
    while index < entryCount {
      index += 1
      // The keys are small integers, which fit in a positive fixint. The
      // values aim to be compact too, so that many unknown values do not
      // add up to much.
      let rawKey: Int64
      do {
        rawKey = try refinementReader.decodeInt64()
      } catch {
        throw bodyFailure("non-integer key in map")
      }

      // Reject the keys that cannot apply to the type, but ignore the keys
      // that are not known, so that later versions can add refinements.
      switch RefinementKey(rawValue: rawKey) {
      case .nullness:
        let isNull: Bool
        do {
          isNull = try refinementReader.decodeBool()
        } catch {
          throw bodyFailure("null refinement is not boolean")
        }
        // A known null would collapse the value to null before it is
        // encoded, but allow it, to encode the whole refinement model.
        if isNull { added.requireNull() } else { added.excludeNull() }
      case .stringPrefix:
        if type != .string {
          throw bodyFailure("string prefix refinement for non-string type")
        }
        let prefixBytes: ArraySlice<UInt8>
        do {
          prefixBytes = try refinementReader.decodeStringBytes()
        } catch {
          throw bodyFailure("string prefix refinement is not string")
        }
        guard let prefix = String(validating: prefixBytes, as: UTF8.self) else {
          throw bodyFailure("string prefix refinement is not valid UTF-8")
        }
        // The encoder made the prefix safe, so take it as it is.
        added.requirePrefix(exactly: prefix)
      case .lengthMin, .lengthMax:
        if !type.isCollectionType {
          throw bodyFailure("length lower bound refinement for non-collection type")
        }
        let bound: Int64
        do {
          bound = try refinementReader.decodeInt64()
        } catch {
          throw bodyFailure("length bound refinement must be integer or [integer, bool] array")
        }
        if rawKey == RefinementKey.lengthMin.rawValue {
          added.limitLength(to: Int(truncatingIfNeeded: bound)...)
        } else {
          added.limitLength(to: ...Int(truncatingIfNeeded: bound))
        }
      case .numberMin, .numberMax:
        if type != .number {
          throw bodyFailure("numeric bound refinement for non-number type")
        }
        // Accept all the encodings of a number, by decoding the bound as a
        // value.
        let boundFailure = bodyFailure("length bound refinement must be [number, bool] array")
        let rawBound: CtyValue
        do {
          rawBound = try decode(&refinementReader, as: .tuple([.number, .bool]), path: [])
        } catch {
          throw boundFailure
        }
        if rawBound.isNull || !rawBound.isKnown {
          throw boundFailure
        }
        let boundValue = rawBound.element(at: .zero)
        let inclusiveValue = rawBound.element(at: .number(1))
        if boundValue.type != .number || !boundValue.isKnown || boundValue.isNull {
          throw boundFailure
        }
        if inclusiveValue.type != .bool || !inclusiveValue.isKnown || inclusiveValue.isNull {
          throw boundFailure
        }
        let bound: CtyValueRange.Bound =
          inclusiveValue.boolValue ? .inclusive(boundValue) : .exclusive(boundValue)
        if rawKey == RefinementKey.numberMin.rawValue {
          added.limitNumber(from: bound)
        } else {
          added.limitNumber(to: bound)
        }
      case nil:
        break
      }
    }

    // Ignore any bytes after the map, so that the format can use them later
    // for more content or for padding.
    return added.refinedValue
  }
}

/// The byte as two lower-case hex digits.
private func hex2(_ byte: UInt8) -> String {
  let text = String(byte, radix: 16)
  return text.count == 1 ? "0" + text : text
}
