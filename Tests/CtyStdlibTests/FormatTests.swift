import Cty
import CtyStdlib
import TestSupport
import Testing

/// A case of TestFormat or TestFormatList: the format, the arguments, and
/// the wanted result or the wanted error message.
struct FormatCase: Sendable {
  let format: CtyValue
  let args: [CtyValue]
  let want: CtyValue?
  let wantError: String

  init(_ format: CtyValue, _ args: [CtyValue], _ want: CtyValue?, _ wantError: String = "") {
    self.format = format
    self.args = args
    self.want = want
    self.wantError = wantError
  }
}

/// Checks a call that must fail with the wanted message if there is one,
/// or else give the wanted value.
func expectFormatResult(
  _ test: FormatCase, sourceLocation: SourceLocation = #_sourceLocation,
  _ call: () throws -> CtyValue
) {
  if !test.wantError.isEmpty {
    do {
      let got = try call()
      Issue.record(
        "no error; want \(test.wantError)\ngot: \(got.debugDescription)",
        sourceLocation: sourceLocation)
    } catch {
      #expect(errorText(error) == test.wantError, sourceLocation: sourceLocation)
    }
    return
  }
  let got: CtyValue
  do {
    got = try call()
  } catch {
    Issue.record(error, sourceLocation: sourceLocation)
    return
  }
  guard let want = test.want else {
    Issue.record("unexpected success \(got.debugDescription); want error")
    return
  }
  #expect(
    got == want, "wrong result\ngot:  \(got.debugDescription)\nwant: \(want.debugDescription)",
    sourceLocation: sourceLocation)
}

private let unknownString = CtyValue.unknown(.string).refinedAsNotNull()

private func unknownString(prefix: String) -> CtyValue {
  CtyValue.unknown(.string).refined {
    $0.excludeNull()
    $0.requirePrefix(exactly: prefix)
  }
}

private let formatCases: [FormatCase] = [
  FormatCase(.string(""), [], .string("")),
  FormatCase(.string("hello"), [], .string("hello")),
  FormatCase(.string("100%% successful"), [], .string("100% successful")),
  FormatCase(.string("100%%"), [], .string("100%")),

  // Default formats
  FormatCase(.string("string %v"), [.string("hello")], .string("string hello")),
  FormatCase(.string("string %[2]v"), [.true, .string("hello")], .string("string hello")),
  FormatCase(.string("string %#v"), [.string("hello")], .string(#"string "hello""#)),
  FormatCase(.string("number %v"), [.number(2)], .string("number 2")),
  FormatCase(.string("number %#v"), [.number(2)], .string("number 2")),
  FormatCase(.string("bool %v"), [.true], .string("bool true")),
  FormatCase(.string("bool %#v"), [.true], .string("bool true")),
  FormatCase(.string("object %v"), [.emptyObject], .string("object {}")),
  FormatCase(.string("tuple %v"), [.emptyTuple], .string("tuple []")),
  FormatCase(
    .string("tuple with unknown %v"), [.tuple([.unknown(.string)])],
    unknownString(prefix: "tuple with unknown ")),
  FormatCase(.string("%%%v"), [.false], .string("%false")),
  FormatCase(.string("%v"), [.null(.bool)], .string("null")),
  FormatCase(.string("%v"), [.null(.dynamic)], .string("null")),

  // Strings
  FormatCase(.string("Hello, %s!"), [.string("Ermintrude")], .string("Hello, Ermintrude!")),
  FormatCase(
    .string("Hello, %[2]s!"), [.string("Stephen"), .string("Ermintrude")],
    .string("Hello, Ermintrude!")),
  FormatCase(
    .string("Hello, %q... if that _is_ your real name!"), [.string("Ermintrude")],
    .string(#"Hello, "Ermintrude"... if that _is_ your real name!"#)),
  FormatCase(.string("This statement is %s"), [.false], .string("This statement is false")),
  FormatCase(.string("This statement is %q"), [.false], .string(#"This statement is "false""#)),
  FormatCase(
    .string("%s"), [.null(.string)], nil,
    #"unsupported value for "%s" at 0: null value cannot be formatted"#),
  FormatCase(
    .string("%s"), [.null(.dynamic)], nil,
    #"unsupported value for "%s" at 0: null value cannot be formatted"#),
  FormatCase(.string("%10s"), [.string("hello")], .string("     hello")),
  FormatCase(.string("%-10s"), [.string("hello")], .string("hello     ")),
  // Three spaces, because this emoji sequence is a single grapheme cluster.
  FormatCase(.string("%4s"), [.string("💃🏿")], .string("   💃🏿")),
  FormatCase(.string("%-4s"), [.string("💃🏿")], .string("💃🏿   ")),
  FormatCase(.string("%q"), [.string("💃🏿")], .string(#""💃🏿""#)),
  FormatCase(.string("%6q"), [.string("💃🏿")], .string(#"   "💃🏿""#)),
  FormatCase(.string("%-6q"), [.string("💃🏿")], .string(#""💃🏿"   "#)),
  FormatCase(.string("%.2s"), [.string("hello")], .string("he")),
  FormatCase(.string("%.2q"), [.string("hello")], .string(#""he""#)),
  FormatCase(.string("%.5s"), [.string("日本語日本語")], .string("日本語日本")),
  FormatCase(.string("%.1q"), [.string("日本語日本語")], .string(#""日""#)),
  FormatCase(.string("%.10s"), [.string("hello")], .string("hello")),
  FormatCase(.string("%4.2s"), [.string("hello")], .string("  he")),
  FormatCase(.string("%6.2q"), [.string("hello")], .string(#"  "he""#)),
  FormatCase(.string("%-4.2s"), [.string("hello")], .string("he  ")),
  FormatCase(.string("%q"), [.string("Hello\nWorld")], .string(#""Hello\nWorld""#)),

  // Booleans
  FormatCase(.string("This statement is %t"), [.false], .string("This statement is false")),
  FormatCase(
    .string("This statement is %[2]t"), [.true, .false], .string("This statement is false")),
  FormatCase(.string("This statement is %t"), [.true], .string("This statement is true")),
  FormatCase(
    .string("This statement is %t"), [.string("false")], .string("This statement is false")),
  FormatCase(
    .string("This statement is %t"), [.null(.bool)], nil,
    #"unsupported value for "%t" at 18: null value cannot be formatted"#),
  FormatCase(
    .string("This statement is %t"), [.null(.dynamic)], nil,
    #"unsupported value for "%t" at 18: null value cannot be formatted"#),

  // Integer Numbers
  FormatCase(
    .string("%d green bottles standing on the wall"), [.number(10)],
    .string("10 green bottles standing on the wall")),
  FormatCase(.string("%[2]d things"), [.number(1), .number(10)], .string("10 things")),
  FormatCase(
    .string("%+d green bottles standing on the wall"), [.number(10)],
    .string("+10 green bottles standing on the wall")),
  FormatCase(
    .string("% d green bottles standing on the wall"), [.number(10)],
    .string(" 10 green bottles standing on the wall")),
  FormatCase(
    .string("%5d green bottles standing on the wall"), [.number(10)],
    .string("   10 green bottles standing on the wall")),
  FormatCase(
    .string("%-5d green bottles standing on the wall"), [.number(10)],
    .string("10    green bottles standing on the wall")),
  FormatCase(
    .string("%d green bottles standing on the wall"), [.true], nil,
    #"unsupported value for "%d" at 0: number required, but have bool"#),
  FormatCase(
    .string("%d green bottles standing on the wall"), [.null(.number)], nil,
    #"unsupported value for "%d" at 0: null value cannot be formatted"#),
  FormatCase(
    .string("%d green bottles standing on the wall"), [.null(.emptyTuple)], nil,
    #"unsupported value for "%d" at 0: null value cannot be formatted"#),
  FormatCase(
    .string("%d green bottles standing on the wall"), [.null(.dynamic)], nil,
    #"unsupported value for "%d" at 0: null value cannot be formatted"#),
  FormatCase(.string("%b"), [.number(5)], .string("101")),
  FormatCase(.string("%o"), [.number(9)], .string("11")),
  FormatCase(.string("%x"), [.number(254)], .string("fe")),
  FormatCase(.string("%X"), [.number(254)], .string("FE")),

  // Floating-point numbers
  FormatCase(.string("%f things"), [.number(10)], .string("10.000000 things")),
  FormatCase(.string("%[2]f things"), [.number(1), .number(10)], .string("10.000000 things")),
  FormatCase(.string("%+f things"), [.number(10)], .string("+10.000000 things")),
  FormatCase(.string("% f things"), [.number(10)], .string(" 10.000000 things")),
  FormatCase(.string("%+f things"), [.number(-10)], .string("-10.000000 things")),
  FormatCase(.string("% f things"), [.number(-10)], .string("-10.000000 things")),
  FormatCase(
    .string("%f things"), [.string("100000000000000000000000000000000000001")],
    .string("100000000000000000000000000000000000001.000000 things")),
  FormatCase(
    .string("%f things"), [.string("1.00000000000000000000000000000000000001")],
    .string("1.000000 things")),
  FormatCase(
    .string("%.4f things"), [.string("1.00000000000000000000000000000000000001")],
    .string("1.0000 things")),
  FormatCase(.string("%.1f things"), [.string("1.06")], .string("1.1 things")),
  FormatCase(.string("%e things"), [.number(1000)], .string("1.000000e+03 things")),
  FormatCase(.string("%E things"), [.number(1000)], .string("1.000000E+03 things")),
  FormatCase(.string("%g things"), [.number(1000)], .string("1000 things")),
  FormatCase(.string("%G things"), [.number(1000)], .string("1000 things")),
  FormatCase(
    .string("%g things"), [.string("0.00000000000000000000001")], .string("1e-23 things")),
  FormatCase(
    .string("%G things"), [.string("0.00000000000000000000001")], .string("1E-23 things")),

  // Unknowns
  FormatCase(.unknown(.string), [.true], unknownString),
  FormatCase(.unknown(.bool), [.true], nil, "string required, but received bool"),
  FormatCase(.string("Hello, %s!"), [.unknown(.string)], unknownString(prefix: "Hello, ")),
  // The trailing "o" is not in the prefix, because the unknown value could
  // start with a combining diacritic, which would combine into a
  // different character.
  FormatCase(.string("Hello%s"), [.unknown(.string)], unknownString(prefix: "Hell")),
  FormatCase(
    .string("Hello, %[2]s!"), [.unknown(.string), .string("Ermintrude")],
    unknownString(prefix: "Hello, ")),
  FormatCase(.string("%s!"), [.unknown(.string)], unknownString),
  FormatCase(.string("%v"), [.dynamic], unknownString),

  // Invalids
  FormatCase(
    .string("%s is not in the args list"), [], nil,
    #"not enough arguments for "%s" at 0: need index 1 but have 0 total"#),
  FormatCase(
    .string("%[3]s is not in the args list"), [.true, .true], nil,
    #"not enough arguments for "%[3]s" at 0: need index 3 but have 2 total"#),
  FormatCase(
    .string("%[0]s is not valid because args are 1-based"), [.true, .true], nil,
    "unrecognized format character '0' at offset 2"),
  FormatCase(
    .string("%v %v %v"), [.true, .true], nil,
    #"not enough arguments for "%v" at 6: need index 3 but have 2 total"#),
  FormatCase(
    .string("%z is not a valid sequence"), [.number(10)], nil,
    #"unsupported format verb 'z' in "%z" at offset 0"#),
  FormatCase(
    .string("%#z is not a valid sequence"), [.number(10)], nil,
    #"unsupported format verb 'z' in "%#z" at offset 0"#),
  FormatCase(
    .string("%012z is not a valid sequence"), [.number(10)], nil,
    #"unsupported format verb 'z' in "%012z" at offset 0"#),
  FormatCase(
    .string("%☠ is not a valid sequence"), [.number(10)], nil,
    "unrecognized format character '☠' at offset 1"),
  // A grammar-level error, so the error does not have the full grapheme
  // cluster.
  FormatCase(
    .string("%💃🏿 is not a valid sequence"), [.number(10)], nil,
    "unrecognized format character '💃' at offset 1"),
  FormatCase(.null(.string), [.number(10)], nil, "argument must not be null"),
  FormatCase(
    .string("no format verbs at all"), [.number(10)], nil,
    "too many arguments; no verbs in format string"),
  FormatCase(
    .string("only one verb %d"), [.number(10), .number(11)], nil,
    "too many arguments; only 1 used by format string"),

  // Marked values
  FormatCase(
    CtyValue.string("hello %s").marked(1), [.string("world")],
    CtyValue.string("hello world").marked(1)),
  FormatCase(
    .string("hello %s"), [CtyValue.string("world").marked(1)],
    CtyValue.string("hello world").marked(1)),
  FormatCase(
    CtyValue.string("hello %s").marked(0), [CtyValue.string("world").marked(1)],
    CtyValue.string("hello world").withMarks(CtyValueMarks(0, 1))),
]

@Test("TestFormat", arguments: formatCases.enumerated().map { ($0.offset, $0.element) })
func format(_ index: Int, _ test: FormatCase) {
  expectFormatResult(test) { try CtyFunction.format.call([test.format] + test.args) }
}

private let formatListCases: [FormatCase] = try! [
  FormatCase(.string(""), [], .list([.string("")])),
  FormatCase(.string("hello"), [], .list([.string("hello")])),
  FormatCase(.string("100%% successful"), [], .list([.string("100% successful")])),
  FormatCase(.string("100%%"), [], .list([.string("100%")])),

  FormatCase(.string("%s"), [.string("hello")], .list([.string("hello")])),
  FormatCase(.string("%s"), [.list([.string("hello")])], .list([.string("hello")])),
  FormatCase(
    .string("%s"), [.list([.string("hello"), .string("world")])],
    .list([.string("hello"), .string("world")])),
  FormatCase(
    .string("%s %s"),
    [
      .list([.string("hello"), .string("goodbye")]),
      .list([.string("world"), .string("universe")]),
    ],
    .list([.string("hello world"), .string("goodbye universe")])),
  FormatCase(
    .string("%s %s"), [.list([.string("hello"), .string("goodbye")]), .string("world")],
    .list([.string("hello world"), .string("goodbye world")])),
  FormatCase(
    .string("%s %s"), [.string("hello"), .list([.string("world"), .string("universe")])],
    .list([.string("hello world"), .string("hello universe")])),
  FormatCase(
    .string("%s %s"),
    [.list([.string("hello"), .string("goodbye")]), .list([.string("world")])],
    .emptyList(of: .string),
    "argument 2 has length 1, which is inconsistent with argument 1 of length 2"),
  FormatCase(
    .string("%s"), [.emptyObject], .emptyList(of: .string),
    #"error on format iteration 0: unsupported value for "%s" at 0: string required, but have object"#
  ),
  // No items, because the given tuple is empty.
  FormatCase(.string("%v"), [.emptyTuple], .emptyList(of: .string)),
  // A null list is like a list whose elements are all null.
  FormatCase(.string("%v"), [.null(.list(.string))], .list([.string("null")])),

  FormatCase(.unknown(.string), [.true], CtyValue.unknown(.list(.string)).refinedAsNotNull()),
  FormatCase(.string("%v"), [.unknown(.string)], .list([unknownString])),
  FormatCase(.string("%v"), [.null(.string)], .list([.string("null")])),
  FormatCase(
    .string("%v"), [.unknown(.list(.string))], CtyValue.unknown(.list(.string)).refinedAsNotNull()),
  FormatCase(
    .string("%v"),
    [
      .list([
        .tuple([.string("hello")]),
        .tuple([.unknown(.string)]),
        .tuple([.string("world")]),
      ])
    ],
    .list([.string(#"["hello"]"#), unknownString, .string(#"["world"]"#)])),
  FormatCase(
    .string("%v"), [.unknown(.tuple([.string]))],
    CtyValue.unknown(.list(.string)).refinedAsNotNull()),
  FormatCase(
    .string("%s %s"), [.unknown(.tuple([.string])), .unknown(.tuple([.string, .string]))],
    CtyValue.unknown(.list(.string)).refinedAsNotNull(),
    "argument 2 has length 2, which is inconsistent with argument 1 of length 1"),
  FormatCase(
    .string("%s %s"), [.list([.string("hi")]), .unknown(.tuple([.string, .string]))],
    CtyValue.unknown(.list(.string)).refinedAsNotNull(),
    "argument 2 has length 2, which is inconsistent with argument 1 of length 1"),
  FormatCase(
    .string("%v"), [.set([.string("hello"), .unknown(.string)])],
    CtyValue.unknown(.list(.string)).refinedAsNotNull()),
  FormatCase(.string("%v"), [.dynamic], CtyValue.unknown(.list(.string)).refinedAsNotNull()),
  FormatCase(.string("%v"), [.null(.dynamic)], .list([.string("null")])),
  FormatCase(
    .string("%v %v"),
    [.null(.dynamic), .list([.string("a"), .null(.string), .string("c")])],
    .list([.string("null a"), .string("null null"), .string("null c")])),
  FormatCase(
    .string("%v %v"),
    [
      .null(.dynamic),
      .list([.null(.dynamic), .null(.dynamic)]),
    ],
    .list([.string("null null"), .string("null null")])),
]

@Test("TestFormatList", arguments: formatListCases.enumerated().map { ($0.offset, $0.element) })
func formatList(_ index: Int, _ test: FormatCase) {
  expectFormatResult(test) { try CtyFunction.formatList.call([test.format] + test.args) }
}
