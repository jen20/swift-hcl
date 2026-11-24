// The field model of a type is what decoding knows about its fields: the
// fields by kind and name, the implied schema, and the types that the
// fields hold. Each type builds its model once, from `hclFields`, and a
// cache keeps it. The build checks the field list, so an invalid list
// fails there, the first time that the type is used.
//
// The schema needs the label names of the block types, and the cycle
// check needs the fields of every type that the type can contain. Those
// types can contain the type itself, so the model computes these parts
// the first time that they are read, from the models of the other types.

import Synchronization

extension HCLTyped {
  /// An error in the field list of a type.
  struct FieldListError: Error, Equatable, CustomStringConvertible {
    /// The name of the type.
    let typeName: String
    /// What is wrong with the field list.
    let message: String

    init(_ type: Any.Type, _ message: String) {
      typeName = String(reflecting: type)
      self.message = message
    }

    var description: String { "invalid hclFields of \(typeName): \(message)" }
  }

  /// The parts of a field model that do not depend on the type of the
  /// fields.
  protocol AnyFieldModel: AnyObject, Sendable {
    /// The label names of the type, from its label fields in order.
    var labelNames: [String] { get }
    /// The types that the fields hold and decode as ``HCLDecodable``,
    /// and whether the release of each field releases its values without
    /// recursion.
    var nestedTypes: [(type: any HCLDecodable.Type, releasesIteratively: Bool)] { get }
  }

  /// The key path of a field, as a dictionary key.
  struct FieldKey: Hashable, Sendable {
    let keyPath: any AnyKeyPath & Sendable

    init(_ keyPath: any AnyKeyPath & Sendable) {
      self.keyPath = keyPath
    }

    static func == (lhs: FieldKey, rhs: FieldKey) -> Bool {
      (lhs.keyPath as AnyKeyPath) == (rhs.keyPath as AnyKeyPath)
    }

    func hash(into hasher: inout Hasher) {
      hasher.combine(keyPath as AnyKeyPath)
    }
  }

  /// The field model of a type.
  ///
  /// The model is immutable after it is built, except for the parts that
  /// a mutex keeps. The fields only hold key paths, closures that decode,
  /// and the values for missing items, which decoding reads from any
  /// thread.
  ///
  /// It is a class because a global cache shares one model for each type.
  package final class FieldModel<Root: HCLDecodable>: AnyFieldModel, Sendable {
    /// The fields, in the order of `hclFields`.
    package let fields: [HCLTypedField<Root, Root.HCLMode>]
    /// The fields by kind and name.
    let index: FieldIndex
    /// The index of the first field with each key path.
    let indices: [FieldKey: Int]
    let labelNames: [String]
    let nestedTypes: [(type: any HCLDecodable.Type, releasesIteratively: Bool)]

    private let derived = Mutex<Result<Derived, FieldListError>?>(nil)

    /// The parts of the model that come from the models of other types.
    struct Derived: Sendable {
      var schema: HCLBodySchema
      var allowsOtherContent: Bool
      var containsItselfRecursively: Bool
    }

    /// Builds the model from the fields, and checks them.
    init(_ fields: [HCLTypedField<Root, Root.HCLMode>]) throws(FieldListError) {
      self.fields = fields
      index = try FieldIndex(fields, of: Root.self)
      var indices: [FieldKey: Int] = [:]
      for (position, field) in fields.enumerated() where indices[FieldKey(field.keyPath)] == nil {
        indices[FieldKey(field.keyPath)] = position
      }
      self.indices = indices
      labelNames = index.labels.map(\.name)
      nestedTypes = fields.compactMap { field in
        field.nested.map { ($0.type, $0.releasesIteratively) }
      }
    }

    /// The schema of the body that the type decodes from, and whether the
    /// type has a remaining body field.
    func schema() throws(FieldListError) -> (schema: HCLBodySchema, allowsOtherContent: Bool) {
      let derived = try derivedParts()
      return (derived.schema, derived.allowsOtherContent)
    }

    /// The schema, for a caller that cannot handle an invalid field list.
    ///
    /// - Precondition: The field list of every type that the type can
    ///   contain is valid.
    func validSchema() -> (schema: HCLBodySchema, allowsOtherContent: Bool) {
      do {
        return try schema()
      } catch {
        preconditionFailure(error.description)
      }
    }

    /// Whether the type can contain itself through a cycle of fields with
    /// no ``HCLBlockList`` field.
    func containsItselfRecursively() throws(FieldListError) -> Bool {
      try derivedParts().containsItselfRecursively
    }

    private func derivedParts() throws(FieldListError) -> Derived {
      if let cached = derived.withLock({ $0 }) {
        return try cached.get()
      }
      // The computation reads the models of other types, so it runs
      // outside the lock. Two threads can both compute the parts, with
      // the same result.
      let result: Result<Derived, FieldListError>
      do {
        result = .success(try computeDerived())
      } catch {
        result = .failure(error)
      }
      derived.withLock { $0 = result }
      return try result.get()
    }

    private func computeDerived() throws(FieldListError) -> Derived {
      var attributes: [HCLAttributeSchema] = []
      var blocks: [HCLBlockHeaderSchema] = []
      for (name, position) in index.attributes.sortedByUTF8() {
        guard case .attribute(let required, _) = fields[position].action else {
          continue
        }
        attributes.append(HCLAttributeSchema(name: name, isRequired: required))
      }
      for (name, position) in index.blocks.sortedByUTF8() {
        guard let blockType = fields[position].blockType else { continue }
        let labelNames = try anyFieldModel(for: blockType).labelNames
        blocks.append(HCLBlockHeaderSchema(type: name, labelNames: labelNames))
      }
      return Derived(
        schema: HCLBodySchema(attributes: attributes, blocks: blocks),
        allowsOtherContent: index.remainingBody != nil,
        containsItselfRecursively: try HCLTyped.containsItselfRecursively(self))
    }
  }

  /// The models of the types, by type.
  private static let fieldModels = Mutex<[ObjectIdentifier: any AnyFieldModel]>([:])

  /// The field model of the type. The first call for a type builds the
  /// model from `hclFields`, and later calls give the same model.
  static func fieldModel<T: HCLDecodable>(
    for type: T.Type
  ) throws(FieldListError) -> FieldModel<T> {
    let id = ObjectIdentifier(type)
    if let cached = fieldModels.withLock({ $0[id] }) {
      return cached as! FieldModel<T>
    }
    // `hclFields` is user code, so the build runs outside the lock. If
    // two threads build the model, the first one that finishes wins.
    let built = try FieldModel(T.hclFields)
    let model = fieldModels.withLock { models in
      if let existing = models[id] {
        return existing
      }
      models[id] = built
      return built
    }
    return model as! FieldModel<T>
  }

  /// The field model of the type, without the type of its fields.
  static func anyFieldModel<T: HCLDecodable>(
    for type: T.Type
  ) throws(FieldListError) -> any AnyFieldModel {
    try fieldModel(for: type)
  }

  /// The field model of the type, for a caller that cannot handle an
  /// invalid field list.
  ///
  /// - Precondition: The field list of the type and of every type that it
  ///   can contain is valid.
  package static func validFieldModel<T: HCLDecodable>(for type: T.Type) -> FieldModel<T> {
    do {
      let model = try fieldModel(for: type)
      // The schema reads the models of the block types, and the cycle
      // check the models of every type that the type can contain, so
      // this checks their field lists too.
      _ = try model.containsItselfRecursively()
      return model
    } catch {
      preconditionFailure(error.description)
    }
  }

  /// The fields of a type, by kind and name. Each index is an index in
  /// `hclFields`.
  struct FieldIndex {
    var attributes: [String: Int] = [:]
    var blocks: [String: Int] = [:]
    var labels: [(index: Int, name: String)] = []
    var remainingBody: Int?
    var body: Int?
    var attributeRange: [String: Int] = [:]
    var attributeNameRange: [String: Int] = [:]
    var attributeValueRange: [String: Int] = [:]
    var definitionRange: Int?
    var typeRange: Int?
    var labelRange: [String: Int] = [:]

    /// Sorts the fields, and checks that each field that can be there
    /// only once is there only once, and that no two fields of a kind
    /// have the same name.
    init<T, Mode>(_ fields: [HCLTypedField<T, Mode>], of type: Any.Type) throws(FieldListError) {
      func only(_ index: inout Int?, _ new: Int, _ name: String) throws(FieldListError) {
        guard index == nil else {
          throw FieldListError(type, "only one \(name) field is permitted")
        }
        index = new
      }

      func named(
        _ indices: inout [String: Int], _ name: String, _ new: Int, _ kind: String
      ) throws(FieldListError) {
        guard indices[name] == nil else {
          throw FieldListError(type, "more than one \(kind) field is named \"\(name)\"")
        }
        indices[name] = new
      }

      var labelNames: [String: Int] = [:]
      for (index, field) in fields.enumerated() {
        switch field.kind {
        case .attribute(let name):
          try named(&attributes, name, index, "attribute")
        case .block(let name):
          try named(&blocks, name, index, "block")
        case .label(let name):
          try named(&labelNames, name, index, "label")
          labels.append((index, name))
        case .remainingBody:
          try only(&remainingBody, index, "remainingBody")
        case .body:
          try only(&body, index, "body")
        case .definitionRange:
          try only(&definitionRange, index, "definitionRange")
        case .typeRange:
          try only(&typeRange, index, "typeRange")
        case .labelRange(let name):
          try named(&labelRange, name, index, "labelRange")
        case .attributeRange(let name):
          try named(&attributeRange, name, index, "attributeRange")
        case .attributeNameRange(let name):
          try named(&attributeNameRange, name, index, "attributeNameRange")
        case .attributeValueRange(let name):
          try named(&attributeValueRange, name, index, "attributeValueRange")
        }
      }
    }
  }
}
