import Cty

extension CtyFunction {
  /// Parses the given string as Comma Separated Values (as defined by RFC
  /// 4180) and returns a list of objects representing the table of data,
  /// using the first row as a header row to define the object attributes.
  ///
  /// The result is a list of an object type whose attributes are the
  /// names in the header row, all strings. Each later row is an object.
  public static let csvDecode = CtyFunction(
    description:
      "Parses the given string as Comma Separated Values (as defined by RFC 4180) and returns a list of objects representing the table of data, using the first row as a header row to define the object attributes.",
    parameters: [.init(name: "str", type: .string)],
    returning: { args in
      let string = args[0]
      if !string.isKnown {
        return .dynamic
      }
      var reader = CSVReader(string.stringValue)
      guard let headers = try csvRead(&reader) else {
        throw CtyError("missing header line")
      }
      var attributeTypes: [String: CtyType] = [:]
      for name in headers {
        if attributeTypes[name] != nil {
          throw CtyError("duplicate column name \(quoteString(name))")
        }
        attributeTypes[name] = .string
      }
      return .list(.object(attributeTypes))
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      let elementType = returnType.elementType
      var reader = CSVReader(args[0].stringValue)
      reader.fieldsPerRecord = elementType.attributeTypes.count

      // The header row says which index is which attribute. The type
      // function has read it already.
      let headers = try csvRead(&reader)!
      var rows: [CtyValue] = []
      while let columns = try csvRead(&reader) {
        var values: [String: CtyValue] = [:]
        for (index, column) in columns.enumerated() {
          values[headers[index]] = .string(column)
        }
        rows.append(.object(values))
      }
      return try .list(of: elementType, rows)
    }
  )

  /// The next record of the reader, with an error message that names the line.
  private static func csvRead(_ reader: inout CSVReader) throws(CtyError) -> [String]? {
    do {
      return try reader.read()
    } catch {
      throw CtyError("CSV parse error on line \(error.line): \(error.error.rawValue)")
    }
  }
}
