// A type lists its fields in code: each ``HCLField`` names a configuration
// item, its kind and a key path. The overloads of the factory functions
// check the type of each field, so a field of a type that decoding cannot
// fill does not compile.
//
// Decoding does not write through the key paths. It decodes each field
// into an ``HCLDecodedFields``, and the initializer of the type reads the
// values from it by key path. So the properties can be `let`.

import Cty

/// The implementation of ``HCLDecoder``.
package enum HCLTyped {}

/// A Swift type that a body decodes into: a type that lists its fields and
/// the configuration items that they hold, and that it initializes from
/// the decoded values.
///
/// ```swift
/// struct Service: HCLDecodable {
///   let name: String
///   let port: Int?
///   let listeners: [Listener]
///
///   static var hclFields: [HCLField<Self>] {
///     [
///       .label("name", \.name),
///       .attribute("port", \.port),
///       .block("listener", \.listeners),
///     ]
///   }
///
///   init(from fields: HCLDecodedFields<Self>) {
///     name = fields[\.name]
///     port = fields[\.port]
///     listeners = fields[\.listeners]
///   }
/// }
/// ```
///
/// Decoding first decodes every field, and collects all the diagnostics.
/// It calls ``init(from:)`` only if the diagnostics have no errors, so each
/// field has a value there.
///
/// The `@HCLDecodable` macro in the `HCLMacros` module can write
/// `hclFields` and `init(from:)` from attributes on the properties.
public protocol HCLDecodable: SendableMetatype {
  /// What the fields of the type can do: ``HCLDecodeOnly`` for a list of
  /// ``HCLField`` values. Swift infers it from ``hclFields``.
  associatedtype HCLMode: HCLFieldMode = HCLDecodeOnly

  /// The fields that hold configuration items. A field that is not in the
  /// list is not decoded.
  ///
  /// Decoding reads the list once for each type, the first time that it
  /// uses the type, and keeps it. So the list must not change. The list
  /// is valid if it has at most one remaining body, body, definition range and
  /// type range field, and no two fields of the same kind have the same
  /// name. Decoding a type whose list, or the list of a type that it can
  /// contain, is not valid stops the program.
  static var hclFields: [HCLTypedField<Self, HCLMode>] { get }

  /// Makes a value from the decoded fields.
  ///
  /// The initializer can check the values, for example two fields
  /// together. To reject them, it throws diagnostics, which must have at
  /// least one error. Decoding then adds them to its diagnostics and gives
  /// no value.
  init(from fields: HCLDecodedFields<Self>) throws(HCLDiagnostics)
}

/// What the fields of an ``HCLDecodable`` type can do. The factories of
/// ``HCLTypedField`` that depend on it are in extensions for each mode.
public protocol HCLFieldMode: SendableMetatype {}

/// The mode of fields that only decode. See ``HCLField``.
public enum HCLDecodeOnly: HCLFieldMode {}

/// A field of a type that only decodes.
public typealias HCLField<Root> = HCLTypedField<Root, HCLDecodeOnly>

/// The decoded values of the fields of an ``HCLDecodable`` type, which its
/// ``HCLDecodable/init(from:)`` reads.
public struct HCLDecodedFields<Root> {
  private let indices: [HCLTyped.FieldKey: Int]
  var values: [Any?]

  init(_ model: HCLTyped.FieldModel<Root>, missingItemRange: HCLRange) where Root: HCLDecodable {
    indices = model.indices
    values = model.fields.map { $0.absent?(missingItemRange) }
  }

  /// The decoded value of the field with the key path.
  ///
  /// - Precondition: A field in ``HCLDecodable/hclFields`` has the key
  ///   path.
  public subscript<V>(_ keyPath: KeyPath<Root, V> & Sendable) -> V {
    guard let index = indices[HCLTyped.FieldKey(keyPath)] else {
      preconditionFailure("\(Root.self).hclFields has no field with key path \(keyPath)")
    }
    guard let value = values[index] as? V else {
      preconditionFailure("the field of \(Root.self) with key path \(keyPath) has no value")
    }
    return value
  }
}
