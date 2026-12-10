// The seed inputs of the fuzz targets: the vendored HCL test files, and
// short inputs written here for the parts that the test files do not reach.

import Cty
import CtyMessagePack
import Foundation

enum Corpus {
  /// Native syntax files.
  static let native: [[UInt8]] =
    vendored(withExtensions: ["hcl", "t", "hcldec"]) + nativeSeeds.map(bytes) + deep

  /// Native syntax expressions: the right side of each attribute in the
  /// files, and some more.
  static let expressions: [[UInt8]] =
    native.flatMap(attributeValues) + expressionSeeds.map(bytes) + deep

  /// Templates: the strings of the files, and some more.
  static let templates: [[UInt8]] = templateSeeds.map(bytes) + native

  /// JSON syntax files.
  static let json: [[UInt8]] = vendored(withExtensions: ["json"]) + jsonSeeds.map(bytes) + deepJSON

  /// The JSON encoding of cty types and values.
  static let ctyJSON: [[UInt8]] = ctyJSONSeeds.map(bytes) + jsonSeeds.map(bytes) + deepJSON

  /// The MessagePack encoding of cty values.
  static let msgpack: [[UInt8]] =
    sampleValues.compactMap {
      try? $0.messagePackEncoded()
    } + [
      [0x91, 0x91, 0x91, 0x91, 0xC0], [0xDD, 0xFF, 0xFF, 0xFF, 0xFF],
      [0xDF, 0xFF, 0xFF, 0xFF, 0xFF],
    ]

  /// The types that the JSON and MessagePack decoders decode as.
  static let decodeTypes: [CtyType] = [
    .dynamic, .string, .number, .bool, .list(.string), .set(.number),
    .map(.dynamic), .object(["a": .string, "b": .list(.number)]),
    .tuple([.string, .dynamic]), .list(.list(.dynamic)),
  ]

  static let nativeWords = [
    "${", "%{", "}", "{", "[", "]", "(", ")", "\"", "\n", "\r\n", "<<EOT\n", "<<-EOT\n", "\nEOT\n",
    "EOT", "for ", " in ", " : ", " => ", "...", "[*]", ".*", " if ", "%{ if ", "%{ endif }",
    "%{ for x in ", "%{ endfor }", "~}", "${~", "? ", " : ", "&&", "||", "!", "==", "!=", "<=",
    "-", "/*", "*/", "#", "//", "\\u", "\\U", "\\", "$${", "%%{", "1e999", "0x", "= ", ",",
    "null", "true", "false", "s", "n", "l", "m", "o", "u", "d", "z", "secret", "format(",
    "range(", "jsondecode(", "setproduct(", "\u{301}", "\u{200B}", "\t", "\u{1F600}",
  ]

  static let jsonWords = [
    "{", "}", "[", "]", "\"", ":", ",", "null", "true", "false", "1e999", "-0", "\\u0000",
    "\\ud800", "${", "%{", "//", "#", "\"value\"", "\"type\"", "\"object\"", "\"list\"",
    "\"map\"", "\"set\"", "\"tuple\"", "\"dynamic\"", "\"string\"", "\"number\"", "\"bool\"",
  ]

  // MARK: - Seeds written here

  private static let nativeSeeds = [
    "a = 1\nb = \"x\"\nc = [1, 2]\nd = { k = v }\n",
    "block \"label\" {\n  nested {\n    x = s\n  }\n}\n",
    "a = <<EOT\nhello ${s}\nEOT\nb = <<-EOT\n    indented\n  EOT\n",
    "a = [for i, v in l : \"${i}=${v}\" if v != \"b\"]\nb = {for k, v in m : k => v...}\n",
    "a = o.b[*]\nb = l.*.x\nc = o[\"a\"]\nd = n > 1 ? s : z\n",
    "a = \"%{ for x in l }${x}%{ endfor }%{ if b }yes%{ else }no%{ endif }\"\n",
    "a = format(\"%5.2f|%-3s|%q\", n, s, s)\nb = jsondecode(\"{\\\"a\\\":[1,2]}\")\n",
    "a = setproduct(l, l)\nb = flatten([l, [l]])\nc = merge(o, m)\nd = secret\n",
    "a = -n\nb = !b\nc = n % 0\nd = n / 0\ne = 1e999 - 1e999\n",
    "a = \"\\u00e9\\U0001F600\\n\\t\\\\\"\n# comment\n// comment\n/* comment */\n",
    "a = \"${\"${\"${s}\"}\"}\"\nb = u + 1\nc = d.x\nd = z.x\n",
  ]

  private static let expressionSeeds = [
    "1 + 2 * 3", "s", "l[0]", "m.k", "o.b[1]", "[for v in l : upper(v)]", "{a = 1, \"b\" = 2}",
    "n > 1 ? \"big\" : \"small\"", "format(\"%d\", n)", "length(l)", "secret", "u", "d[*].x",
    "l[*]", "foo.bar[0].baz", "range(3)", "jsonencode(o)", "(((1)))", "<<EOT\nx\nEOT\n",
    "-1e308 * 10", "\"a\" == \"a\"", "coalesce(z, s)", "lookup(m, \"k\", 0)",
  ]

  private static let templateSeeds = [
    "hello ${s}", "%{ for x in l }${x},%{ endfor }", "%{ if b }yes%{ else }no%{ endif }",
    "${~ s ~}", "$${literal} %%{literal}", "${upper(s)} ${n + 1}",
    "%{ for k, v in m }${k}=${v}%{ endfor }",
  ]

  private static let jsonSeeds = [
    #"{"a": 1, "b": "x", "c": [1, 2], "d": {"k": "v"}}"#,
    #"{"block": {"label": {"x": "${s}"}}}"#,
    #"{"a": "%{ for x in l }${x}%{ endfor }", "//": "comment"}"#,
    #"{"a": [{"b": null}, true, false, -1.5e3]}"#,
    #"{"a": "é😀"}"#,
  ]

  private static let ctyJSONSeeds = [
    #""string""#, #"["list","number"]"#, #"["object",{"a":"string","b":["list","bool"]}]"#,
    #"["tuple",["string","dynamic"]]"#, #"["map",["set","number"]]"#, #""dynamic""#,
    #"{"value":"x","type":"string"}"#, #"{"value":[1,2],"type":["list","number"]}"#,
    #"["a", 1, true, null, {"b": []}]"#, "1e400", "-0", #""\u0000""#,
  ]

  private static let sampleValues: [CtyValue] = [
    .string("x"), .number(1), .number(-1.5), .number(1e300), .true, .null(.string),
    .tuple([.string("a"), .number(2), .false]),
    .object(["a": .string("x"), "b": .tuple([.number(1)])]),
    try! .list([.string("a"), .string("b")]), try! .set([.number(1), .number(2)]),
    try! .map(["k": .number(1)]), .unknown(.string), .dynamic,
  ]

  /// Inputs nested deeper than recursion on a 512 KiB stack can go.
  private static let deep: [[UInt8]] = [
    "a = " + String(repeating: "[", count: 1500), "a = " + String(repeating: "(", count: 1500),
    "a = " + String(repeating: "{a=", count: 1000),
    "a = \"" + String(repeating: "${\"", count: 1000),
    "a = " + String(repeating: "-", count: 3000) + "1",
    "a = " + String(repeating: "!", count: 3000) + "true",
    "a = " + String(repeating: "b ? ", count: 1000) + "1",
    "a = 1" + String(repeating: " + 1", count: 1000),
    "a = x" + String(repeating: ".a[0]", count: 800),
    String(repeating: "b {\n", count: 1000),
    "a = \"" + String(repeating: "%{if true}", count: 400),
    "a = " + String(repeating: "[for x in l : ", count: 300),
  ].map(bytes)

  private static let deepJSON: [[UInt8]] = [
    String(repeating: "[", count: 4000), String(repeating: "{\"a\":", count: 800),
    "{\"a\": " + String(repeating: "[", count: 4000) + "}",
  ].map(bytes)

  // MARK: - Helpers

  private static func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

  /// The files in Tests/Vendor with the given extensions.
  private static func vendored(withExtensions extensions: Set<String>) -> [[UInt8]] {
    let vendor = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Vendor")
    guard
      let enumerator = FileManager.default.enumerator(at: vendor, includingPropertiesForKeys: nil)
    else { return [] }
    var files: [[UInt8]] = []
    for case let url as URL in enumerator {
      let name = url.lastPathComponent
      let matches =
        extensions.contains(url.pathExtension)
        || (extensions.contains("json") && name.hasSuffix(".hcl.json"))
      if matches, let data = try? Data(contentsOf: url) {
        files.append(Array(data))
      }
    }
    // The order of the enumerator is not fixed, so sort for a fixed run.
    return files.sorted { $0.lexicographicallyPrecedes($1) }
  }

  /// The text after `=` on each line of a file.
  private static func attributeValues(_ file: [UInt8]) -> [[UInt8]] {
    String(decoding: file, as: UTF8.self).split(separator: "\n").compactMap { line in
      guard let equals = line.firstIndex(of: "=") else { return nil }
      let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
      return value.isEmpty ? nil : Array(value.utf8)
    }
  }
}
