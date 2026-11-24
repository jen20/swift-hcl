extension HCLSyntax {
  /// A sequence of bytes of native syntax source, tagged with a type and
  /// its range in the source file.
  public struct Token: Hashable, Sendable {
    /// The type of the token.
    public var type: TokenType

    /// The bytes of the token, a slice of the source.
    public var bytes: ArraySlice<UInt8>

    /// The range of the token in the source file.
    public var range: HCLRange

    /// Creates a token.
    public init(type: TokenType, bytes: ArraySlice<UInt8>, range: HCLRange) {
      self.type = type
      self.bytes = bytes
      self.range = range
    }

    /// The bytes of the token as text.
    public var text: String { String(decoding: bytes, as: UTF8.self) }
  }

  /// The type of a token.
  public enum TokenType: Hashable, Sendable, CaseIterable {
    /// `{`
    case openBrace
    /// `}`
    case closeBrace
    /// `[`
    case openBracket
    /// `]`
    case closeBracket
    /// `(`
    case openParen
    /// `)`
    case closeParen
    /// The `"` that opens a quoted template.
    case openQuote
    /// The `"` that closes a quoted template.
    case closeQuote
    /// The introducer of a heredoc template, such as `<<EOT` and its newline.
    case openHeredoc
    /// The closing marker of a heredoc template.
    case closeHeredoc

    /// `*`
    case star
    /// `/`
    case slash
    /// `+`
    case plus
    /// `-`
    case minus
    /// `%`
    case percent

    /// `=`
    case equal
    /// `==`
    case doubleEqual
    /// `!=`
    case notEqual
    /// `<`
    case lessThan
    /// `<=`
    case lessThanOrEqual
    /// `>`
    case greaterThan
    /// `>=`
    case greaterThanOrEqual

    /// `&&`
    case and
    /// `||`
    case or
    /// `!`
    case bang

    /// `.`
    case dot
    /// `,`
    case comma

    /// `::`
    case doubleColon
    /// `...`
    case ellipsis
    /// `=>`
    case fatArrow

    /// `?`
    case question
    /// `:`
    case colon

    /// `${` or `${~`
    case templateInterpolation
    /// `%{` or `%{~`
    case templateControl
    /// `}` or `~}` at the end of a template sequence.
    case templateSequenceEnd

    /// Literal text of a quoted template, which can contain backslash
    /// escapes.
    case quotedLiteral
    /// Literal text of a heredoc or bare template, which cannot contain
    /// backslash escapes.
    case stringLiteral
    /// A number literal.
    case numberLiteral
    /// An identifier.
    case identifier

    /// A comment.
    case comment

    /// A newline.
    case newline
    /// The end of the input.
    case endOfFile

    // The rest are not in the language. The scanner finds them so that the
    // parser can give good diagnostics.

    /// `&`, which is not in the language.
    case bitwiseAnd
    /// `|`, which is not in the language.
    case bitwiseOr
    /// `~`, which is not in the language.
    case bitwiseNot
    /// `^`, which is not in the language.
    case bitwiseXor
    /// `**`, which is not in the language.
    case starStar
    /// `'`, which is not in the language.
    case apostrophe
    /// The backtick character, which is not in the language.
    case backtick
    /// `;`, which is not in the language.
    case semicolon
    /// Tab characters, which are not in the language.
    case tabs
    /// A character that is not in the language.
    case invalid
    /// A byte that is not valid UTF-8.
    case badUTF8
    /// A newline in a quoted template, which is not allowed.
    case quotedNewline
  }

  /// Reports whether the token opens a flush heredoc, `<<-`.
  static func tokenOpensFlushHeredoc(_ token: Token) -> Bool {
    token.type == .openHeredoc && token.bytes.starts(with: [0x3C, 0x3C, 0x2D])
  }

  /// Gives diagnostics for tokens that are never valid in the native syntax,
  /// so that the parser does not have to look for them everywhere. It limits
  /// how often it repeats a diagnostic.
  static func checkInvalidTokens(_ tokens: [Token]) -> HCLDiagnostics {
    var diagnostics = HCLDiagnostics()

    var toldBitwise = 0
    var toldExponent = 0
    var toldBacktick = 0
    var toldApostrophe = 0
    var toldSemicolon = 0
    var toldTabs = 0
    var toldBadUTF8 = 0

    func invalid(_ summary: String, _ detail: String, _ token: Token) {
      diagnostics.append(
        .error(summary, detail: detail, subject: token.range))
    }

    for token in tokens {
      switch token.type {
      case .bitwiseAnd, .bitwiseOr, .bitwiseXor, .bitwiseNot:
        if toldBitwise < 4 {
          let suggestion =
            switch token.type {
            case .bitwiseAnd: " Did you mean boolean AND (\"&&\")?"
            case .bitwiseOr: " Did you mean boolean OR (\"||\")?"
            case .bitwiseNot: " Did you mean boolean NOT (\"!\")?"
            default: ""
            }
          invalid(
            "Unsupported operator", "Bitwise operators are not supported.\(suggestion)", token)
          toldBitwise += 1
        }
      case .starStar:
        if toldExponent < 1 {
          invalid(
            "Unsupported operator",
            "\"**\" is not a supported operator. Exponentiation is not supported as an operator.",
            token)
          toldExponent += 1
        }
      case .backtick:
        // Report only alternate backticks, so that the start and the end
        // of the same backtick-quoted string get one diagnostic.
        if toldBacktick % 2 == 0 {
          invalid(
            "Invalid character",
            "The \"`\" character is not valid. To create a multi-line string, use the \"heredoc\" syntax, like \"<<EOT\".",
            token)
        }
        if toldBacktick <= 2 {
          toldBacktick += 1
        }
      case .apostrophe:
        if toldApostrophe % 2 == 0 {
          invalid(
            "Invalid character",
            "Single quotes are not valid. Use double quotes (\") to enclose strings.", token)
        }
        if toldApostrophe <= 2 {
          toldApostrophe += 1
        }
      case .semicolon:
        if toldSemicolon < 1 {
          invalid(
            "Invalid character",
            "The \";\" character is not valid. Use newlines to separate arguments and blocks, and commas to separate items in collection values.",
            token)
          toldSemicolon += 1
        }
      case .tabs:
        if toldTabs < 1 {
          invalid(
            "Invalid character",
            "Tab characters may not be used. The recommended indentation style is two spaces per indent.",
            token)
          toldTabs += 1
        }
      case .badUTF8:
        if toldBadUTF8 < 1 {
          invalid(
            "Invalid character encoding",
            "All input files must be UTF-8 encoded. Ensure that UTF-8 encoding is selected in your editor.",
            token)
          toldBadUTF8 += 1
        }
      case .quotedNewline:
        invalid(
          "Invalid multi-line string",
          "Quoted strings may not be split over multiple lines. To produce a multi-line string, either use the \\n escape to represent a newline character or use the \"heredoc\" multi-line template syntax.",
          token)
      case .invalid:
        // The bytes are compared, so invalid UTF-8 matches neither quote.
        if token.bytes.elementsEqual("“".utf8) || token.bytes.elementsEqual("”".utf8) {
          invalid(
            "Invalid character",
            "\"Curly quotes\" are not valid here. These can sometimes be inadvertently introduced when sharing code via documents or discussion forums. It might help to replace the character with a \"straight quote\".",
            token)
        } else {
          invalid("Invalid character", "This character is not used within the language.", token)
        }
      default:
        break
      }
    }
    return diagnostics
  }

  /// The UTF-8 byte order mark.
  static let utf8BOM: [UInt8] = [0xEF, 0xBB, 0xBF]

  /// The number of bytes of the UTF-8 byte order mark at the start of the
  /// source: 3 if it has one, else 0.
  static func utf8BOMLength(_ source: [UInt8]) -> Int {
    source.starts(with: utf8BOM) ? utf8BOM.count : 0
  }
}
