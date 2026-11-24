import Cty
import Testing

@Suite struct CtyStringsPrefixTests {
  static let safeKnownPrefixCases: [(input: String, want: String)] = [
    ("", ""),
    // The "a" is discarded because it might combine with diacritics to follow
    ("a", ""),
    // The final o is discarded because it might combine with diacritics to follow
    ("boo", "bo"),
    // The final \r is discarded because it could combine with \r\n to produce a single grapheme cluster
    ("boop\r", "boop"),
    // Hangul syllables can combine arbitrarily, so we must trim of trailing ones
    ("hello 가", "hello "),
    // We conservatively trim the whole emoji sequence because other emoji modifiers might come in later unicode specs
    ("hello 🤷🏽‍♂️", "hello "),
    // A subsequent character avoids the need to trim
    ("hello 🤷🏽‍♂️ ", "hello 🤷🏽‍♂️ "),
    // "Person Shrugging" can potentially combine with subsequent skin tone modifiers or ZWJ followed by gender presentation modifiers
    ("hello 🤷", "hello "),
    // A subsequent character avoids the need to trim
    ("hello 🤷 ", "hello 🤷 "),
    // U+200D is "zero width joiner"
    ("hello 🤷\u{200d}", "hello "),
    // This is the beginning of a "regional indicator symbol", which are supposed to appear in pairs but we only have one here
    ("hello \u{1f1e6}", "hello "),
    // This is the regional indicator symbol pair "AA"
    ("hello \u{1f1e6}\u{1f1e6}", "hello "),
    // A subsequent character avoids the need to trim
    ("hello \u{1f1e6}\u{1f1e6} ", "hello \u{1f1e6}\u{1f1e6} "),
    // e.g. prefix of an Amazon EC2 object identifier
    ("ami-", "ami-"),
    // e.g. prefix of a variable name
    ("foo_", "foo_"),
    // e.g. prefix of a JSON object
    ("{\"foo\":", "{\"foo\":"),
    // e.g. prefix of a program in a C-like language?
    ("beep();", "beep();"),
    // e.g. prefix of a URL with a known scheme
    ("https://", "https://"),
    // e.g. windows filesystem path with a known drive letter
    ("c:\\", "c:\\"),
    // e.g. prefix of a JSON document that includes a partially-known array
    ("[\"foo\",", "[\"foo\","),
    // e.g. prefix of a traversal through attributes
    ("foo.bar.", "foo.bar."),
    // e.g. prefix of a program in a C-like language?
    ("beep(", "beep("),
    // e.g. prefix of a program in a C-like language?
    ("beep()", "beep()"),
    // e.g. prefix of a JSON object
    ("{", "{"),
    // e.g. fragment of JSON
    ("[{}", "[{}"),
    // e.g. prefix of a JSON array
    ("[", "["),
    // e.g. fragment of JSON
    ("[[]", "[[]"),
    // e.g. partial Unix-style command line
    ("whatever |", "whatever |"),
    // e.g. prefix of a URL with a query string
    ("https://example.com/foo?", "https://example.com/foo?"),
    ("boop!", "boop!"),
    // A reference to somebody's home directory
    ("ls ~", "ls ~"),
    // A space always disambiguates whether our suffix is safe
    ("a ", "a "),
    // A tab always disambiguates whether our suffix is safe
    ("a\t", "a\t"),
    // e.g. incomplete email address
    ("username@", "username@"),
    // e.g. start of a single-linecomment in some machine languages, or a "hashtag"
    ("#", "#"),
    // e.g. start of a reference to a Perl scalar
    ("print $", "print $"),
    // e.g. start of a reference to a Perl hash
    ("print %", "print %"),
    // e.g. start of a pessimistic version constraint in some version constraint syntaxes
    ("^", "^"),
    // e.g. the "address of" operator in some programming languages
    ("foo(&", "foo(&"),
    // e.g. multiplying by something
    ("foo *", "foo *"),
    // e.g. addition
    ("foo +", "foo +"),
    // e.g. we know it's a JSON string but we don't know the content yet
    ("[\"", "[\""),
    // e.g. a string in a JSON-like language that also supports single quotes!
    ("['", "['"),
  ]

  @Test("TestSafeKnownPrefix", arguments: safeKnownPrefixCases)
  func safeKnownPrefix(input: String, want: String) {
    let got = CtyValue.safeKnownPrefix(of: input)
    #expect(
      Array(got.unicodeScalars) == Array(want.unicodeScalars),
      "wrong result\ninput: \(input.debugDescription)\ngot:   \(got.debugDescription)\nwant:  \(want.debugDescription)"
    )
  }
}
