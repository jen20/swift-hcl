extension CtyConvert {
  /// Converts a value whose type was the dynamic type when the
  /// conversion was made, now that its type is known, or fails if it
  /// cannot.
  static func dynamicFixup(_ type: CtyType, _ value: CtyValue, at path: PathLink?)
    -> Deferred<CtyValue>
  {
    // The error gets the path of the value, so that its path starts at
    // the value that the caller converts.
    convertDeferred(value, type).mapError { CtyPathError(path: PathLink.path(path), $0) }
  }

  /// The target type, with each dynamic type in it replaced by the
  /// type in the same place in the source type.
  ///
  /// The types must be compatible for conversion. Where the kinds of the
  /// inner types do not match, which happens between maps and objects with
  /// optional attributes, the target type stays.
  static func dynamicReplace(_ source: CtyType?, _ target: CtyType) -> Trampoline<CtyType> {
    .later {
      // A nil source means that there is no source type.
      guard let source, source != .dynamic else {
        return .value(target)
      }

      /// The element type of the target, with the dynamic types in it
      /// replaced by the one type that all of `types` convert to.
      func replaceUnified(_ types: [CtyType], _ element: CtyType) -> Trampoline<CtyType> {
        unifyDeferred(types, unsafe: true).then { dynamicReplace($0?.type, element) }
      }

      switch (target.kind, source.kind) {
      case (.dynamic, _):
        return .value(source)

      // A map converts from a map or an object.
      case (.map(let element), .map(let sourceElement)):
        return dynamicReplace(sourceElement, element).map { .map($0) }
      case (.map(let element), .object(let object)):
        return replaceUnified(object.attributeTypes, element).map { .map($0) }

      // An object converts from an object or a map.
      case (.object(let object), _):
        let attributes = object.sortedAttributes
        var types: [String: CtyType] = [:]
        return Trampoline.forEach(attributes) { name, type in
          let sourceType: CtyType
          switch source.kind {
          case .map(let element):
            sourceType = element
          case .object(let sourceObject):
            // An attribute that the source does not have is optional, and
            // keeps its type, even if it is dynamic.
            guard let attribute = sourceObject[name] else {
              types[name] = type
              return .done
            }
            sourceType = attribute
          default:
            return .done
          }
          return dynamicReplace(sourceType, type).map {
            types[name] = $0
          }
        }.map { .object(types) }

      // A set or a list converts from a set, a list or a tuple.
      case (.set(let element), .set(let sourceElement)),
        (.set(let element), .list(let sourceElement)):
        return dynamicReplace(sourceElement, element).map { .set($0) }
      case (.set(let element), .tuple(let types)):
        return replaceUnified(types, element).map { .set($0) }
      case (.list(let element), .set(let sourceElement)),
        (.list(let element), .list(let sourceElement)):
        return dynamicReplace(sourceElement, element).map { .list($0) }
      case (.list(let element), .tuple(let types)):
        return replaceUnified(types, element).map { .list($0) }

      // A tuple converts only from a tuple.
      case (.tuple(let targetTypes), .tuple(let sourceTypes)):
        var types: [CtyType] = []
        return Trampoline.forEach(zip(sourceTypes, targetTypes)) { source, target in
          dynamicReplace(source, target).map {
            types.append($0)
          }
        }.map { .tuple(types) }

      default:
        return .value(target)
      }
    }
  }

  /// The attributes of an object type in the order of their names.
  static func sortedAttributes(_ type: CtyType) -> [(name: String, type: CtyType)] {
    guard case .object(let node) = type.storage else {
      preconditionFailure("not an object type")
    }
    return Array(zip(node.attributeNames, node.types))
  }
}
