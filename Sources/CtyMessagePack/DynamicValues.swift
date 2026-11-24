// A value encoded as the dynamic type is an array of two
// elements: the JSON of its type, as binary, and the value. Encoding.swift
// writes it and Decoding.swift reads it. This file holds the JSON of the
// type.

import Cty

extension MessagePack {
  /// The JSON of a type.
  static func encodeTypeJSON(_ type: CtyType) throws(CtyError) -> [UInt8] {
    try type.jsonEncoded()
  }

  /// The type of its JSON.
  static func decodeTypeJSON(_ json: ArraySlice<UInt8>) throws(CtyError) -> CtyType {
    try CtyType(json: json)
  }
}
