// A conversion is a tree of nodes, which
// `apply` interprets, and both run as deferred computations, so that the
// depth of a type or a value does not grow the system stack.
// The nodes keep their children in release slots, so that the release of
// a deep tree does not overflow the stack either.

/// A conversion that `getConversion` made: the target type, the kind of
/// conversion, and the conversions of the parts of the value.
///
/// It is a class so that its children can be in release slots.
final class ConversionNode: Sendable {
  /// The kinds of conversion.
  enum Kind {
    /// Gives the value as it is.
    case passthrough
    /// Converts a value of the dynamic type when its type is known.
    case dynamicFixup(CtyType)
    /// Converts between primitive types.
    case primitive(PrimitiveConversion)
    /// A conversion that always gives the value, such as the conversion
    /// of an empty tuple to an empty list.
    case constant(CtyValue)
    /// An object to an object. The children are the conversions of
    /// the attributes with the names, in order.
    case objectToObject(outType: CtyType, names: [String])
    /// A tuple to a tuple. The children are the conversions of the
    /// elements.
    case tupleToTuple
    /// A collection to a list. The child is the element
    /// conversion.
    case collectionToList(elementType: CtyType)
    /// A collection to a set.
    case collectionToSet(elementType: CtyType)
    /// A collection to a map.
    case collectionToMap(elementType: CtyType)
    /// A tuple to a set. The children are the conversions of the
    /// elements.
    case tupleToSet
    /// A tuple to a list.
    case tupleToList(unsafe: Bool)
    /// An object to a map. The children are the conversions of the
    /// attributes with the names, in order.
    case objectToMap(elementType: CtyType, names: [String], unsafe: Bool)
    /// A map to an object. The children are the conversions of the
    /// attributes with the names, in order. An attribute that needs no
    /// conversion has no name in the list.
    case mapToObject(objectType: CtyType, names: [String])
    /// A value to a capsule value.
    case toCapsule(CtyType, @Sendable (CtyValue, CtyPath) throws -> any Sendable)
    /// A capsule value to a value.
    case fromCapsule(@Sendable (any Sendable, CtyPath) throws -> CtyValue)
  }

  /// The target type.
  let out: CtyType
  let kind: Kind
  var children: [ConversionNode?] { childSlot.value }

  /// The storage of ``children``, whose release does not recurse.
  private let childSlot: ReleaseSlot<[ConversionNode?]>

  init(out: CtyType, kind: Kind, children: [ConversionNode?]) {
    self.out = out
    self.kind = kind
    self.childSlot = ReleaseSlot(children)
  }
}

/// A path that shares its steps with the path of the parent value, so that
/// a step into a value costs no copy of the path. `nil` is the empty path.
///
/// It is a class so that the paths of many values can share their steps.
final class PathLink: Sendable {
  var parent: PathLink? { parentSlot.value }
  let step: CtyPathStep

  /// The storage of ``parent``, whose release does not recurse.
  private let parentSlot: ReleaseSlot<PathLink?>

  init(_ parent: PathLink?, _ step: CtyPathStep) {
    self.parentSlot = ReleaseSlot(parent)
    self.step = step
  }

  /// The path from the root to the link.
  static func path(_ link: PathLink?) -> CtyPath {
    var steps: [CtyPathStep] = []
    var link = link
    while let current = link {
      steps.append(current.step)
      link = current.parent
    }
    return CtyPath(steps.reversed())
  }
}

extension CtyConvert {
  /// The kind and the children of a conversion node.
  typealias Plan = (kind: ConversionNode.Kind, children: [ConversionNode?])

  /// An error at the path with the message.
  static func pathError(at path: PathLink?, _ message: String) -> CtyPathError {
    CtyPathError(path: PathLink.path(path), message: message)
  }

  static func getConversion(_ source: CtyType, _ target: CtyType, unsafe: Bool)
    -> Trampoline<ConversionNode?>
  {
    getConversionKnown(source, target, unsafe: unsafe).map { plan in
      plan.map { ConversionNode(out: target, kind: $0.kind, children: $0.children) }
    }
  }

  /// Converts a value with a conversion node: the standard checks, then
  /// the conversion.
  static func apply(_ node: ConversionNode, to value: CtyValue, at path: PathLink?)
    -> Deferred<CtyValue>
  {
    .later {
      if value.isMarked {
        // Convert the value without its marks, then mark the result with
        // the same marks.
        let (raw, marks) = value.unmarked()
        return apply(node, to: raw, at: path).map { $0.withMarks(marks) }
      }

      if node.out == .dynamic {
        // Conversion to the dynamic type gives the value as it is.
        return .value(value)
      }
      let isKnown = value.isKnown
      if !isKnown || value.isNull {
        // Unknown and null results have no optional attributes in their
        // types, as the results of the conversions of known values have
        // none, so that collections have one element type.
        let out = node.out.withoutOptionalAttributes()
        let type = dynamicReplace(value.type, out).run()
        return .value(isKnown ? .null(type) : prepareUnknownResult(value.range, type))
      }

      return applyKnown(node, to: value, at: path)
    }
  }

  /// Converts a known value that is not null and not marked.
  static func applyKnown(_ node: ConversionNode, to value: CtyValue, at path: PathLink?)
    -> Deferred<CtyValue>
  {
    switch node.kind {
    case .passthrough:
      return .value(value)
    case .dynamicFixup(let type):
      return dynamicFixup(type, value, at: path)
    case .primitive(let conversion):
      return .later { .value(try conversion.convert(value, at: path)) }
    case .constant(let result):
      return .value(result)
    case .objectToObject(let outType, let names):
      return objectToObject(node, outType, names, value, at: path)
    case .tupleToTuple:
      return tupleToTuple(node, value, at: path)
    case .collectionToList(let elementType):
      return collectionToList(elementType, node.children[0], value, at: path)
    case .collectionToSet(let elementType):
      return collectionToSet(elementType, node.children[0], value, at: path)
    case .collectionToMap(let elementType):
      return collectionToMap(elementType, node.children[0], value, at: path)
    case .tupleToSet:
      return tupleToSet(node, value, at: path)
    case .tupleToList(let unsafe):
      return tupleToList(node, unsafe, value, at: path)
    case .objectToMap(let elementType, let names, let unsafe):
      return objectToMap(node, elementType, names, unsafe, value, at: path)
    case .mapToObject(let objectType, let names):
      return mapToObject(node, objectType, names, value, at: path)
    case .toCapsule(let type, let convert):
      return .later { .value(.capsule(type, try convert(value, PathLink.path(path)))) }
    case .fromCapsule(let convert):
      return .later { .value(try convert(value.encapsulatedValue, PathLink.path(path))) }
    }
  }

  static func getConversionKnown(_ source: CtyType, _ target: CtyType, unsafe: Bool)
    -> Trampoline<Plan?>
  {
    .later {
      switch (source.kind, target.kind) {
      case (_, .dynamic):
        // Conversion to the dynamic type allows any type, so it
        // gives the value as it is.
        return .value((.passthrough, []))

      case (.dynamic, _) where unsafe:
        // The type of the value is not known yet. Assume that the
        // conversion will succeed, and check when the value comes.
        return .value((.dynamicFixup(target), []))

      case _ where source.isPrimitive && target.isPrimitive:
        return .value(
          primitiveConversion(source, target, unsafe: unsafe).map { (.primitive($0), []) })

      case (.object, .object):
        return conversionObjectToObject(source, target, unsafe: unsafe)

      case (.tuple, .tuple):
        return conversionTupleToTuple(source, target, unsafe: unsafe)

      case (.list(let sourceElement), .list(let targetElement)),
        (.set(let sourceElement), .list(let targetElement)):
        if sourceElement == targetElement {
          // A set to a list of the same element type needs no element
          // conversion.
          return .value((.collectionToList(elementType: targetElement), [nil]))
        }
        return getConversion(sourceElement, targetElement, unsafe: unsafe).map { element in
          element.map { (.collectionToList(elementType: targetElement), [$0]) }
        }

      case (.list, .set) where !unsafe:
        // A list to a set loses information: the order, and the
        // duplicate elements. So it is unsafe.
        return .value(nil)

      case (.list(let sourceElement), .set(let targetElement)),
        (.set(let sourceElement), .set(let targetElement)):
        return getConversion(sourceElement, targetElement, unsafe: unsafe).map { element in
          if sourceElement == targetElement {
            return (.collectionToSet(elementType: targetElement), [nil])
          }
          return element.map { (.collectionToSet(elementType: targetElement), [$0]) }
        }

      case (.map(let sourceElement), .map(let targetElement)):
        return getConversion(sourceElement, targetElement, unsafe: unsafe).map { element in
          element.map { (.collectionToMap(elementType: targetElement), [$0]) }
        }

      case (.tuple, .list(let targetElement)):
        return conversionTupleToList(source, targetElement, unsafe: unsafe)

      case (.tuple, .set(let targetElement)):
        return conversionTupleToSet(source, targetElement, unsafe: unsafe)

      case (.object, .map(let targetElement)):
        return conversionObjectToMap(source, targetElement, unsafe: unsafe)

      case (.map, .object):
        // The keys of the map may not match the attributes of the
        // object, so it is unsafe.
        return unsafe ? conversionMapToObject(source, target, unsafe: unsafe) : .value(nil)

      // Capsule types take part only in unsafe conversions, because
      // nothing is known about their conversions. There is never a
      // conversion to the same type.
      case _ where !unsafe || source == target:
        return .value(nil)
      case (_, .capsule(let capsule)):
        if let make = capsule.operations?.conversionTo,
          let plan = conversionToCapsule(source, target, make)
        {
          return .value(plan)
        }
      case (.capsule, _): break
      default: return .value(nil)
      }

      if case .capsule(let capsule) = source.kind, let make = capsule.operations?.conversionFrom,
        let plan = conversionFromCapsule(source, target, make)
      {
        return .value(plan)
      }
      return .value(nil)
    }
  }

  static func callerConversion(_ node: Trampoline<ConversionNode?>) -> Trampoline<CtyConversion?> {
    node.map { $0.map { CtyConversion(.node($0)) } }
  }

  /// An unknown value of the target type, with the refinements that the
  /// range of the source value gives it.
  static func prepareUnknownResult(_ sourceRange: CtyValueRange, _ targetType: CtyType)
    -> CtyValue
  {
    let sourceType = sourceRange.type

    var result = CtyValue.unknown(targetType)
    if !sourceRange.canBeNull {
      result = result.refinedAsNotNull()
    }

    switch (sourceType.kind, targetType.kind) {
    case (.object(let object), .map):
      // A map from an object has an element for each attribute.
      return result.refined { $0.limitLength(to: object.attributeNames.count) }
    case (.tuple(let types), .list):
      // A list from a tuple has an element for each element of the tuple.
      return result.refined { $0.limitLength(to: types.count) }
    case (.tuple(let types), .set):
      // Elements of a set from a tuple can coalesce, but there are at most
      // as many as in the tuple, and at least one if the tuple has any.
      if types.count <= 1 {
        return result.refined { $0.limitLength(to: types.count) }
      }
      return result.refined {
        $0.limitLength(to: 1...)
        $0.limitLength(to: ...types.count)
      }
    case _ where sourceType.isCollectionType && targetType.isCollectionType:
      // A conversion keeps the length, but elements of a set can coalesce.
      // A set from a collection with elements has at least one.
      var minimum = sourceRange.minimumLength
      if case .set = targetType.kind { minimum = min(minimum, 1) }
      return result.refined {
        $0.limitLength(to: minimum...)
        if let maximum = sourceRange.maximumLength { $0.limitLength(to: ...maximum) }
      }
    default:
      return result
    }
  }
}
