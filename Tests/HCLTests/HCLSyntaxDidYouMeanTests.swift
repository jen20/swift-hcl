import Testing

// Internal declaration used: closeName. The tests call it directly.
@testable import HCL

private let keywords = ["false", "true", "null"]

private let nameSuggestionCases: [(String, String?)] = [
  ("true", "true"),
  ("false", "false"),
  ("null", "null"),
  ("bananas", nil),
  ("NaN", nil),
  ("Inf", nil),
  ("Infinity", nil),
  ("void", nil),
  ("undefined", nil),

  ("ture", "true"),
  ("tru", "true"),
  ("tre", "true"),
  ("treu", "true"),
  ("rtue", "true"),

  ("flase", "false"),
  ("fales", "false"),
  ("flse", "false"),
  ("fasle", "false"),
  ("fasel", "false"),
  ("flue", "false"),

  ("nil", "null"),
  ("nul", "null"),
  ("unll", "null"),
  ("nll", "null"),
]

@Test("TestNameSuggestion", arguments: nameSuggestionCases)
private func nameSuggestionTest(_ input: String, _ want: String?) {
  #expect(closeName(to: input, in: keywords) == want)
}
