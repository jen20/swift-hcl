import Cty
import CtyStdlib
import Testing

/// A case with a string, a substring, its replacement and a result.
struct ReplaceCase: Sendable, CustomTestStringConvertible {
  let input: CtyValue
  let substr: CtyValue
  let replace: CtyValue
  let want: CtyValue

  init(_ input: CtyValue, _ substr: CtyValue, _ replace: CtyValue, _ want: CtyValue) {
    self.input = input
    self.substr = substr
    self.replace = replace
    self.want = want
  }

  var testDescription: String { input.debugDescription }
}

@Test(
  "TestReplace",
  arguments: [
    ReplaceCase(.string("hello"), .string("l"), .string(""), .string("heo")),
    ReplaceCase(.string("😸😸😸😾😾😾"), .string("😾"), .string("😸"), .string("😸😸😸😸😸😸")),
    ReplaceCase(.string("😸😸😸😸😸😾"), .string("😾"), .string("😸"), .string("😸😸😸😸😸😸")),
  ])
func replace(_ test: ReplaceCase) {
  expectResult(test.want) {
    try CtyFunction.replace(test.input, test.substr, test.replace)
  }
  // The regex_replace case calls replace too, not regexReplace.
  expectResult(test.want) {
    try CtyFunction.replace(test.input, test.substr, test.replace)
  }
}

@Test("TestRegexReplace")
func regexReplace() {
  let tests = [
    ReplaceCase(.string("-ab-axxb-"), .string("a(x*)b"), .string("T"), .string("-T-T-")),
    ReplaceCase(.string("-ab-axxb-"), .string("a(x*)b"), .string("${1}W"), .string("-W-xxW-")),
  ]
  for test in tests {
    expectResult(test.want) {
      try CtyFunction.regexReplace(test.input, test.substr, test.replace)
    }
  }
}

@Test("TestRegexReplaceInvalidRegex")
func regexReplaceInvalidRegex() {
  #expect(throws: (any Error).self, "expected an error") {
    try CtyFunction.regexReplace(.string(""), .string("("), .string(""))
  }
}
