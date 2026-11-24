// The regex functions with Go results that the other tests do
// not check, the choice of regex engine, and the known
// differences of the Swift `Regex` engine from Go regexp. The wanted
// values come from Go 1.27 regexp and strings.

import Cty
import CtyStdlib
import TestSupport
import Testing

private func strings(_ values: [String]) throws -> CtyValue {
  try .list(of: .string, values.map { CtyValue.string($0) })
}

@Test(
  "regexall leaves out an empty match right after a match, as go-cty does",
  arguments: [
    ("x*", "abc", ["", "", "", ""]),
    ("a*", "baaac", ["", "aaa", ""]),
    ("", "héllo", ["", "", "", "", "", ""]),
  ])
func regexAllEmptyMatches(_ pattern: String, _ string: String, _ want: [String]) throws {
  #expect(try CtyFunction.regexAll(.string(pattern), .string(string)) == strings(want))
}

@Test(
  "regex_replace expands the replacement as go-cty does",
  arguments: [
    ("-ab-axxb-", "a(x*)b", "$$1", "-$1-$1-"),
    ("-ab-axxb-", "a(?P<x>x*)b", "<${x}>", "-<>-<xx>-"),
    ("-ab-axxb-", "a(x*)b", "$1W", "---"),
    ("-ab-axxb-", "a(x*)b", "$2.$0.${1", "-.ab.${1-.axxb.${1-"),
    ("-ab-axxb-", "a(x*)b", "$01|$", "-|$-|$-"),
    ("abc", "x*", "-", "-a-b-c-"),
    ("baaac", "a*", "-", "-b-c-"),
  ])
func regexReplaceExpands(_ string: String, _ pattern: String, _ replace: String, _ want: String)
  throws
{
  #expect(
    try CtyFunction.regexReplace(.string(string), .string(pattern), .string(replace))
      == .string(want))
}

@Test(
  "replace with an empty substring puts the replacement around each character",
  arguments: [("héllo", "-h-é-l-l-o-"), ("", "-")])
func replaceEmptySubstring(_ string: String, _ want: String) throws {
  #expect(try CtyFunction.replace(.string(string), .string(""), .string("-")) == .string(want))
}

@Test func regexWithoutAMatchFails() {
  #expect(throws: CtyError("pattern did not match any part of the given string")) {
    try CtyFunction.regex(.string("[0-9]+"), .string("abc"))
  }
}

@Test func regexWithNamedAndUnnamedGroupsFails() {
  for function in [CtyFunction.regex, CtyFunction.regexAll] {
    #expect {
      try function(.string("(?P<a>x)(y)"), .string("xy"))
    } throws: { error in
      let error = try #require(error as? CtyFunction.ArgumentError)
      return error.index == 0
        && errorText(error)
          == "invalid regexp pattern: cannot mix both named and unnamed capture groups"
    }
  }
}

@Test func regexWithAnInvalidPatternFailsOnThePattern() {
  #expect {
    try CtyFunction.regex(.string("("), .string(""))
  } throws: { error in
    let error = try #require(error as? CtyFunction.ArgumentError)
    return error.index == 0 && errorText(error).hasPrefix("invalid regexp pattern: ")
  }
}

@Test func regexGivesNullForAGroupThatDidNotMatch() throws {
  #expect(
    try CtyFunction.regex(.string("(a)|(b)"), .string("b"))
      == .tuple([.null(.string), .string("b")]))
}

/// An engine that matches each pattern as plain text, to show that the
/// functions use the engine they are given.
private struct LiteralEngine: CtyRegexEngine {
  struct Compiled: CtyCompiledRegex {
    let pattern: String
    var captureNames: [String?] { [] }

    func matches(in string: String, limit: Int) -> [CtyRegexMatch] {
      var matches: [CtyRegexMatch] = []
      var rest = string[...]
      while matches.count < limit, let range = rest.firstRange(of: pattern) {
        matches.append(CtyRegexMatch(range: range, captures: []))
        rest = string[range.upperBound...]
      }
      return matches
    }
  }

  func compile(_ pattern: String) throws(CtyRegexError) -> Compiled {
    guard !pattern.isEmpty else { throw CtyRegexError(.invalidPattern, "empty") }
    return Compiled(pattern: pattern)
  }
}

@Test func functionsUseTheGivenEngine() throws {
  let engine = LiteralEngine()
  #expect(try CtyFunction.regex(engine: engine)(.string("a+"), .string("xa+y")) == .string("a+"))
  #expect(
    try CtyFunction.regexAll(engine: engine)(.string("."), .string("a.b.")) == strings([".", "."]))
  #expect(
    try CtyFunction.regexReplace(engine: engine)(.string("a.b"), .string("."), .string("$0$0"))
      == .string("a..b"))
  #expect(throws: CtyRegexError(.invalidPattern, "empty")) {
    try CtyFunction.regexReplace(engine: engine)(.string("a"), .string(""), .string(""))
  }
}

// Known differences of CtySwiftRegexEngine from Go regexp. Each
// case checks the Go result as a known issue. If CtySwiftRegexEngine starts to
// give the Go result, Swift Testing reports that the known issue did not
// occur, and the case must move to the tests that must pass.

@Test(
  "CtySwiftRegexEngine matches as Go regexp",
  arguments: [
    (#"\pL+"#, "héllo1", ["héllo"], "Swift Regex rejects \\pL, it needs \\p{L}"),
    ("a{,3}", "a{,3}", ["a{,3}"], "Swift Regex reads {,3} as a repetition, RE2 reads it as text"),
    (#"\s"#, "\u{0B} \t", [" ", "\t"], "Swift Regex \\s matches U+000B, RE2 \\s does not"),
  ])
func swiftRegexEngineDifferences(
  _ pattern: String, _ string: String, _ want: [String], _ difference: String
) {
  withKnownIssue("\(difference)") {
    try expectResult(strings(want)) {
      try CtyFunction.regexAll(.string(pattern), .string(string))
    }
  }
}

@Test func swiftRegexEngineRejectsBackreferences() {
  withKnownIssue("Swift Regex runs backreferences, RE2 rejects them") {
    #expect(throws: CtyFunction.ArgumentError.self) {
      try CtyFunction.regex(.string(#"(\d)\1"#), .string("11"))
    }
  }
}
