import Testing

// Internal declarations used: HCLJSON.parseFileContent and the parse tree.
// The tests call the internal parser and compare its tree.
@testable import HCL

struct JSONParseCase: Sendable, CustomTestStringConvertible {
  var id: String
  var input: TestBytes
  var start: HCLPosition
  var tree: String
  var diagnostics: String

  init(_ id: String, _ input: TestBytes, start: HCLPosition, tree: String, diagnostics: String) {
    self.id = id
    self.input = input
    self.start = start
    self.tree = tree
    self.diagnostics = diagnostics
  }

  var testDescription: String { id }
}

private let parseCases: [JSONParseCase] = [
  JSONParseCase(
    "TestParse/true", "true", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Bool true :1,1,0-1,5,4
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/false", "false", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Bool false :1,1,0-1,6,5
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/null", "null", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Null :1,1,0-1,5,4
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/undefined", "undefined", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,10,9
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON keyword
        Detail The JavaScript identifier "undefined" cannot be used in JSON.
        Subject :1,1,0-1,10,9
        Context nil
      """#),
  JSONParseCase(
    "TestParse/flase", "flase", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,6,5
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON keyword
        Detail "flase" is not a valid JSON keyword. Did you mean "false"?
        Subject :1,1,0-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "TestParse/\"hello\"", "\"hello\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "hello" :1,1,0-1,8,7
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/\"hello\\nworld\"", "\"hello\\nworld\"",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "hello\nworld" :1,1,0-1,15,14
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/\"hello_\\\"world\\\"\"", "\"hello \\\"world\\\"\"",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "hello \"world\"" :1,1,0-1,18,17
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/\"hello_\\\\\"", "\"hello \\\\\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "hello \\" :1,1,0-1,11,10
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/\"hello", "\"hello", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,7,6
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,7,6-1,8,7
        Context :1,1,0-1,7,6
      """#),
  JSONParseCase(
    "TestParse/\"he\\llo\"", "\"he\\llo\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,9,8
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,6,5-1,7,6
        Context :1,1,0-1,9,8
      """#),
  JSONParseCase(
    "TestParse/1", "1", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number 1 :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/1.2", "1.2", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number 1.2 :1,1,0-1,4,3
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/-1", "-1", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number -1 :1,1,0-1,3,2
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/1.2e5", "1.2e5", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number 120000 :1,1,0-1,6,5
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/1.2e+5", "1.2e+5", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number 120000 :1,1,0-1,7,6
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/1.2e-5", "1.2e-5", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number 1.2e-05 :1,1,0-1,7,6
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/.1", ".1", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,3,2
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON number
        Detail There is a syntax error in the given JSON number.
        Subject :1,1,0-1,3,2
        Context nil
      """#),
  JSONParseCase(
    "TestParse/+2", "+2", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,3,2
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON number
        Detail There is a syntax error in the given JSON number.
        Subject :1,1,0-1,3,2
        Context nil
      """#),
  JSONParseCase(
    "TestParse/1_2", "1 2", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number 1 :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Extraneous data after value
        Detail Extra characters appear after the JSON value.
        Subject :1,3,2-1,4,3
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":_true}", "{\"hello\": true}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Object :1,1,0-1,16,15 open=:1,1,0-1,2,1 close=:1,15,14-1,16,15
        Attr "hello" :1,2,1-1,9,8
          Bool true :1,11,10-1,15,14
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":_true,_\"bye\":_false}", "{\"hello\": true, \"bye\": false}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Object :1,1,0-1,30,29 open=:1,1,0-1,2,1 close=:1,29,28-1,30,29
        Attr "hello" :1,2,1-1,9,8
          Bool true :1,11,10-1,15,14
        Attr "bye" :1,17,16-1,22,21
          Bool false :1,24,23-1,29,28
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/{}", "{}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Object :1,1,0-1,3,2 open=:1,1,0-1,2,1 close=:1,2,1-1,3,2
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":true", "{\"hello\":true", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Unclosed object
        Detail No closing brace was found for this JSON object.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":true]", "{\"hello\":true]",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Mismatched braces
        Detail A JSON object must be closed with a brace, not a bracket.
        Subject :1,15,14-1,15,14
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":true,}", "{\"hello\":true,}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Trailing comma in object
        Detail JSON does not permit a trailing comma after the final property in an object.
        Subject :1,14,13-1,15,14
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{true:false}", "{true:false}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Invalid object property name
        Detail A JSON object property name must be a string
        Subject :1,2,1-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":_true,_\"hello\":_true}", "{\"hello\": true, \"hello\": true}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Object :1,1,0-1,31,30 open=:1,1,0-1,2,1 close=:1,30,29-1,31,30
        Attr "hello" :1,2,1-1,9,8
          Bool true :1,11,10-1,15,14
        Attr "hello" :1,17,16-1,24,23
          Bool true :1,26,25-1,30,29
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/{\"hello\":_true,_\"hello\":_true,_\"hello\",_true}",
    "{\"hello\": true, \"hello\": true, \"hello\", true}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing object value
        Detail A JSON object attribute must have a value, introduced by a colon.
        Subject :1,39,38-1,40,39
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"hello\",_\"world\"}", "{\"hello\", \"world\"}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing object value
        Detail A JSON object attribute must have a value, introduced by a colon.
        Subject :1,9,8-1,10,9
        Context nil
      """#),
  JSONParseCase(
    "TestParse/[]", "[]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Array :1,1,0-1,3,2 open=:1,1,0-1,2,1
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/[true]", "[true]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Array :1,1,0-1,7,6 open=:1,1,0-1,2,1
        Bool true :1,2,1-1,6,5
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/[true,_false]", "[true, false]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Array :1,1,0-1,14,13 open=:1,1,0-1,2,1
        Bool true :1,2,1-1,6,5
        Bool false :1,8,7-1,13,12
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/[[]]", "[[]]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Array :1,1,0-1,5,4 open=:1,1,0-1,2,1
        Array :1,2,1-1,4,3 open=:1,2,1-1,3,2
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "TestParse/[", "[", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing value
        Detail The JSON data ends prematurely.
        Subject :1,2,1-1,2,1
        Context nil
      Diagnostic error Unclosed object
        Detail No closing bracket was found for this JSON array.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "TestParse/[true", "[true", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Unclosed object
        Detail No closing bracket was found for this JSON array.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "TestParse/]", "]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing array element value
        Detail A JSON value must start with a brace, a bracket, a number, a string, or a keyword.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "TestParse/[true,]", "[true,]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Trailing comma in array
        Detail JSON does not permit a trailing comma after the final value in an array.
        Subject :1,6,5-1,7,6
        Context nil
      """#),
  JSONParseCase(
    "TestParse/[[],]", "[[],]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Trailing comma in array
        Detail JSON does not permit a trailing comma after the final value in an array.
        Subject :1,4,3-1,5,4
        Context nil
      """#),
  JSONParseCase(
    "TestParse/[\"hello\":true]", "[\"hello\":true]",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Invalid array value
        Detail A colon is not used to introduce values in a JSON array.
        Subject :1,15,14-1,15,14
        Context nil
      """#),
  JSONParseCase(
    "TestParse/[true}", "[true}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Mismatched brackets
        Detail A JSON array must be closed with a bracket, not a brace.
        Subject :1,7,6-1,7,6
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"wrong\"=true}", "{\"wrong\"=true}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing property value colon
        Detail JSON uses a colon as its name/value delimiter, not an equals sign.
        Subject :1,9,8-1,10,9
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"wrong\"_=_true}", "{\"wrong\" = true}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing property value colon
        Detail JSON uses a colon as its name/value delimiter, not an equals sign.
        Subject :1,10,9-1,11,10
        Context nil
      """#),
  JSONParseCase(
    "TestParse/{\"wrong\"_true}", "{\"wrong\" true}",
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing property value colon
        Detail A colon must appear between an object property's name and its value.
        Subject :1,10,9-1,14,13
        Context nil
      """#),
]

private let parseWithPosCases: [JSONParseCase] = [
  JSONParseCase(
    "TestParseWithPos/true", "true", start: HCLPosition(line: 3, column: 10, byte: 0),
    tree: #"""
      Bool true :3,10,0-3,14,4
      """#,
    diagnostics: #"""
      """#)
]

// More errors of the parser, and strings and numbers that Go HCL
// checks with encoding/json. The trees and diagnostics are those of Go HCL
// with Go 1.27, whose json.Unmarshal gives the offsets of string errors.
private let extraParseCases: [JSONParseCase] = [
  JSONParseCase(
    "\"he\\llo\"", "\"he\\llo\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,9,8
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,6,5-1,7,6
        Context :1,1,0-1,9,8
      """#),
  JSONParseCase(
    "\"é\\u1x\"", "\"é\\u1x\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,8,8
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,9,8-1,10,9
        Context :1,1,0-1,8,8
      """#),
  JSONParseCase(
    "\"\\ud800\\uzz\"", "\"\\ud800\\uzz\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,13,12
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,13,12-1,14,13
        Context :1,1,0-1,13,12
      """#),
  JSONParseCase(
    "\"\\ud800A\"", "\"\\ud800A\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "�A" :1,1,0-1,10,9
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "\"\\xe2\\x82\"", [0x22, 0xE2, 0x82, 0x22], start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "��" :1,1,0-1,5,4
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "\"\\uDFFF\\uD800\"", "\"\\uDFFF\\uD800\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "��" :1,1,0-1,15,14
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "\"😀\"", "\"😀\"", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      String "😀" :1,1,0-1,4,6
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "\"ab\\xe2\\x82", [0x22, 0x61, 0x62, 0xE2, 0x82],
    start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,6,5
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,4,3-1,5,4
        Context :1,1,0-1,6,5
      """#),
  JSONParseCase(
    "\"\\", "\"\\", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,3,2
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON string
        Detail There is a syntax error in the given JSON string.
        Subject :1,2,1-1,3,2
        Context :1,1,0-1,3,2
      """#),
  JSONParseCase(
    "01", "01", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,3,2
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON number
        Detail There is a syntax error in the given JSON number.
        Subject :1,1,0-1,3,2
        Context nil
      """#),
  JSONParseCase(
    "1.", "1.", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,3,2
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON number
        Detail There is a syntax error in the given JSON number.
        Subject :1,1,0-1,3,2
        Context nil
      """#),
  JSONParseCase(
    "-", "-", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON number
        Detail There is a syntax error in the given JSON number.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "-0.0e-0", "-0.0e-0", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Number -0 :1,1,0-1,8,7
      """#,
    diagnostics: #"""
      """#),
  JSONParseCase(
    "1e5.0", "1e5.0", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,6,5
      """#,
    diagnostics: #"""
      Diagnostic error Invalid JSON number
        Detail There is a syntax error in the given JSON number.
        Subject :1,1,0-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "{\"a\" 1}", "{\"a\" 1}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing property value colon
        Detail A colon must appear between an object property's name and its value.
        Subject :1,6,5-1,7,6
        Context nil
      """#),
  JSONParseCase(
    "{\"a\"}", "{\"a\"}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing object value
        Detail A JSON object attribute must have a value, introduced by a colon.
        Subject :1,5,4-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "{\"a\"=1}", "{\"a\"=1}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing property value colon
        Detail JSON uses a colon as its name/value delimiter, not an equals sign.
        Subject :1,5,4-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "[1 2]", "[1 2]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing attribute seperator comma
        Detail A comma must appear between each value in an array.
        Subject :1,6,5-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "[1:2]", "[1:2]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Invalid array value
        Detail A colon is not used to introduce values in a JSON array.
        Subject :1,6,5-1,6,5
        Context nil
      """#),
  JSONParseCase(
    "[1}", "[1}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Mismatched brackets
        Detail A JSON array must be closed with a bracket, not a brace.
        Subject :1,4,3-1,4,3
        Context nil
      """#),
  JSONParseCase(
    "{\"a\":1]", "{\"a\":1]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Mismatched braces
        Detail A JSON object must be closed with a brace, not a bracket.
        Subject :1,8,7-1,8,7
        Context nil
      """#),
  JSONParseCase(
    "{\"a\":1 \"b\":2}", "{\"a\":1 \"b\":2}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing attribute seperator comma
        Detail A comma must appear between each property definition in an object.
        Subject :1,14,13-1,14,13
        Context nil
      """#),
  JSONParseCase(
    "{\"a\":1", "{\"a\":1", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Unclosed object
        Detail No closing brace was found for this JSON object.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "{", "{", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing value
        Detail The JSON data ends prematurely.
        Subject :1,2,1-1,2,1
        Context nil
      Diagnostic error Invalid object property name
        Detail A JSON object property name must be a string
        Subject :1,2,1-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "{{}:1}", "{{}:1}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Invalid object property name
        Detail A JSON object property name must be a string
        Subject :1,2,1-1,3,2
        Context nil
      """#),
  JSONParseCase(
    "[1,]", "[1,]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Trailing comma in array
        Detail JSON does not permit a trailing comma after the final value in an array.
        Subject :1,3,2-1,4,3
        Context nil
      """#),
  JSONParseCase(
    "{\"a\":1,}", "{\"a\":1,}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Trailing comma in object
        Detail JSON does not permit a trailing comma after the final property in an object.
        Subject :1,7,6-1,8,7
        Context nil
      """#),
  JSONParseCase(
    "}", "}", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing JSON value
        Detail A JSON value must start with a brace, a bracket, a number, a string, or a keyword.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "]", "]", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Missing array element value
        Detail A JSON value must start with a brace, a bracket, a number, a string, or a keyword.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "@", "@", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Invalid :1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Invalid start of value
        Detail A JSON value must start with a brace, a bracket, a number, a string, or a keyword.
        Subject :1,1,0-1,2,1
        Context nil
      """#),
  JSONParseCase(
    "true false", "true false", start: HCLPosition(line: 1, column: 1, byte: 0),
    tree: #"""
      Bool true :1,1,0-1,5,4
      """#,
    diagnostics: #"""
      Diagnostic error Extraneous data after value
        Detail Extra characters appear after the JSON value.
        Subject :1,6,5-1,11,10
        Context nil
      """#),
]

private func checkParse(_ test: JSONParseCase) {
  let (tree, root, diagnostics) = HCLJSON.parseFileContent(
    test.input.bytes, filename: "", start: test.start)
  #expect(dumpJSONNode(root, in: tree) == test.tree)
  #expect(dumpJSONDiagnostics(diagnostics) == test.diagnostics)
}

@Test("TestParse", arguments: parseCases)
private func parse(_ test: JSONParseCase) {
  checkParse(test)
}

@Test("TestParseWithPos", arguments: parseWithPosCases)
private func parseWithPosition(_ test: JSONParseCase) {
  checkParse(test)
}

@Test("Parse errors, strings and numbers as in Go HCL", arguments: extraParseCases)
private func parseExtra(_ test: JSONParseCase) {
  checkParse(test)
}
