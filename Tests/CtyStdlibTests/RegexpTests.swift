import Cty
import CtyStdlib
import Testing

private let uriPattern =
  #"^(?:(?P<scheme>[^:/?#]+):)?(?://(?P<authority>[^/?#]*))?(?P<path>[^?#]*)(?:\?(?P<query>[^#]*))?(?:#(?P<fragment>.*))?"#

private let uriParts = CtyValue.object([
  "scheme": .string("http"),
  "authority": .string("www.ics.uci.edu"),
  "path": .string("/pub/ietf/uri/"),
  "query": .null(.string),  // query portion isn't present at all, because there's no ?
  "fragment": .string("Related"),
])

@Test(
  "TestRegex",
  arguments: [
    Binary(.string("[a-z]+"), .string("135abc456def789"), .string("abc")),
    Binary(
      .string("([0-9]*)([a-z]*)"), .string("135abc456def"),
      .tuple([.string("135"), .string("abc")])),
    Binary(
      .string(uriPattern), .string("http://www.ics.uci.edu/pub/ietf/uri/#Related"), uriParts),
    Binary(
      .string("([0-9]*)([a-z]*)"), .unknown(.string),
      CtyValue.unknown(.tuple([.string, .string])).refinedAsNotNull()),
    Binary(
      .string("(?P<num>[0-9]*)"), .unknown(.string),
      CtyValue.unknown(.object(["num": .string])).refinedAsNotNull()),
    Binary(.unknown(.string), .string("135abc456def"), .dynamic),
    Binary(
      CtyValue.string("[a-z]+").marked(CtyMark(1)), .string("135abc456def789"),
      CtyValue.string("abc").marked(CtyMark(1))),
    Binary(
      .string("[a-z]+"), CtyValue.string("135abc456def789").marked(CtyMark(2)),
      CtyValue.string("abc").marked(CtyMark(2))),
  ])
func regex(_ test: Binary) {
  expectResult(test.want) { try CtyFunction.regex(test.a, test.b) }
}

@Test(
  "TestRegexAll",
  arguments: try [
    Binary(
      .string("[a-z]+"), .string("135abc456def789"), .list([.string("abc"), .string("def")])),
    Binary(
      .string("([0-9]*)([a-z]*)"), .string("135abc456def"),
      .list([
        .tuple([.string("135"), .string("abc")]),
        .tuple([.string("456"), .string("def")]),
      ])),
    Binary(
      .string(uriPattern), .string("http://www.ics.uci.edu/pub/ietf/uri/#Related"),
      .list([uriParts])),
    Binary(
      .string("([0-9]*)([a-z]*)"), .unknown(.string),
      CtyValue.unknown(.list(.tuple([.string, .string]))).refinedAsNotNull()),
    Binary(
      .string("(?P<num>[0-9]*)"), .unknown(.string),
      CtyValue.unknown(.list(.object(["num": .string]))).refinedAsNotNull()),
    Binary(
      .unknown(.string), .string("135abc456def"),
      CtyValue.unknown(.list(.dynamic)).refinedAsNotNull()),
  ])
func regexAll(_ test: Binary) {
  expectResult(test.want) { try CtyFunction.regexAll(test.a, test.b) }
}
