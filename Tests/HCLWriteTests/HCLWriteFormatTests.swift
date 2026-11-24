import HCLWrite
import Testing

private struct FormatCase: Sendable {
  var input: String
  var want: String

  init(_ input: String, _ want: String) {
    self.input = input
    self.want = want
  }
}

private let formatCases: [FormatCase] = [
  // 00
  FormatCase(
    "",
    ""),
  // 01
  FormatCase(
    "a=1",
    "a = 1"),
  // 02
  FormatCase(
    "a=b.c",
    "a = b.c"),
  // 03
  FormatCase(
    "a=b[c]",
    "a = b[c]"),
  // 04
  FormatCase(
    "a=b()[c]",
    "a = b()[c]"),
  // 05
  FormatCase(
    "a=[\"hello\"][0]",
    "a = [\"hello\"][0]"),
  // 06
  FormatCase(
    "( a+2 )",
    "(a + 2)"),
  // 07
  FormatCase(
    "( a*2 )",
    "(a * 2)"),
  // 08
  FormatCase(
    "( a+-2 )",
    "(a + -2)"),
  // 09
  FormatCase(
    "( a*-2 )",
    "(a * -2)"),
  // 10
  FormatCase(
    "(-2+1)",
    "(-2 + 1)"),
  // 11
  FormatCase(
    "foo(1, -2,a*b, b,c)",
    "foo(1, -2, a * b, b, c)"),
  // 12
  FormatCase(
    "foo(a,b...)",
    "foo(a, b...)"),
  // 13
  FormatCase(
    "! true",
    "!true"),
  // 14
  FormatCase(
    "a=\"hello ${ name }\"",
    "a = \"hello ${name}\""),
  // 15
  FormatCase(
    "a=\"hello ${~ name ~}\"",
    "a = \"hello ${~name~}\""),
  // 16
  FormatCase(
    "a=\"${b}${c}${ d } ${e}\"",
    "a = \"${b}${c}${d} ${e}\""),
  // 17
  FormatCase(
    "\"%{if true}${var.foo}%{endif}\"",
    "\"%{if true}${var.foo}%{endif}\""),
  // 18
  FormatCase(
    "b{}",
    "b {}"),
  // 19
  FormatCase(
    """

    "${
    hello
    }"

    """,
    """

    "${
      hello
    }"

    """),
  // 20
  FormatCase(
    """

    foo(
    1,
    - 2,
    a*b,
    b,
    c,
    )

    """,
    """

    foo(
      1,
      -2,
      a * b,
      b,
      c,
    )

    """),
  // 21
  FormatCase(
    "a?b:c",
    "a ? b : c"),
  // 22
  FormatCase(
    "[ [ ] ]",
    "[[]]"),
  // 23
  FormatCase(
    "[for x in y : x]",
    "[for x in y : x]"),
  // 24
  FormatCase(
    "[for x in [y] : x]",
    "[for x in [y] : x]"),
  // 25
  FormatCase(
    """

    [
    [
    a
    ]
    ]

    """,
    """

    [
      [
        a
      ]
    ]

    """),
  // 26
  FormatCase(
    """

    [[
    a
    ]]

    """,
    """

    [[
      a
    ]]

    """),
  // 27
  FormatCase(
    """

    [[
    [
    a
    ]
    ]]

    """,
    """

    [[
      [
        a
      ]
    ]]

    """),
  // 28: degenerate case with asymmetrical brackets
  FormatCase(
    """

    [[
    [
    a
    ]]
    ]

    """,
    """

    [[
      [
        a
      ]]
    ]

    """),
  // 29
  FormatCase(
    """

    b {
    a = 1
    }

    """,
    """

    b {
      a = 1
    }

    """),
  // 30
  FormatCase(
    """

    b {a = 1}

    """,
    """

    b { a = 1 }

    """),
  // 31
  FormatCase(
    """

    a = 1
    bungle = 2

    """,
    """

    a      = 1
    bungle = 2

    """),
  // 32
  FormatCase(
    """

    a = 1

    bungle = 2

    """,
    """

    a = 1

    bungle = 2

    """),
  // 33
  FormatCase(
    """

    a = 1 # foo
    bungle = 2

    """,
    """

    a      = 1 # foo
    bungle = 2

    """),
  // 34
  FormatCase(
    """

    a = 1 # foo
    bungle = "bonce" # baz

    """,
    """

    a      = 1       # foo
    bungle = "bonce" # baz

    """),
  // 35
  FormatCase(
    """

    # here we go
    a = 1 # foo
    bungle = "bonce" # baz

    """,
    """

    # here we go
    a      = 1       # foo
    bungle = "bonce" # baz

    """),
  // 36
  FormatCase(
    """

    foo {} # here we go
    a = 1 # foo
    bungle = "bonce" # baz

    """,
    """

    foo {}           # here we go
    a      = 1       # foo
    bungle = "bonce" # baz

    """),
  // 37
  FormatCase(
    """

    a = 1 # foo
    bungle = "bonce" # baz
    zebra = "striped" # baz

    """,
    """

    a      = 1         # foo
    bungle = "bonce"   # baz
    zebra  = "striped" # baz

    """),
  // 38
  FormatCase(
    """

    a = 1 # foo
    bungle = (
        "bonce"
    ) # baz
    zebra = "striped" # baz

    """,
    """

    a = 1 # foo
    bungle = (
      "bonce"
    )                 # baz
    zebra = "striped" # baz

    """),
  // 39
  FormatCase(
    """

    a="apple"# foo
    bungle=(# woo parens
    "bonce"
    )# baz
    zebra="striped"# baz

    """,
    """

    a = "apple" # foo
    bungle = (  # woo parens
      "bonce"
    )                 # baz
    zebra = "striped" # baz

    """),
  // 40
  FormatCase(
    """

    𝒜 = 1 # foo
    bungle = "🇬🇧" # baz
    zebra = "striped" # baz

    """,
    """

    𝒜      = 1         # foo
    bungle = "🇬🇧"       # baz
    zebra  = "striped" # baz

    """),
  // 41
  FormatCase(
    """

    foo {
    # ...
    }

    """,
    """

    foo {
      # ...
    }

    """),
  // 42
  FormatCase(
    """

    foo = {
    # ...
    }

    """,
    """

    foo = {
      # ...
    }

    """),
  // 43
  FormatCase(
    """

    foo = [
    # ...
    ]

    """,
    """

    foo = [
      # ...
    ]

    """),
  // 44
  FormatCase(
    """

    foo = [{
    # ...
    }]

    """,
    """

    foo = [{
      # ...
    }]

    """),
  // 45
  FormatCase(
    """

    foo {
    bar {
    # ...
    }
    }

    """,
    """

    foo {
      bar {
        # ...
      }
    }

    """),
  // 46
  FormatCase(
    """

    foo {
    bar = {
    # ...
    }
    }

    """,
    """

    foo {
      bar = {
        # ...
      }
    }

    """),
  // 47
  FormatCase(
    """

    foo {
    bar = [
    # ...
    ]
    }

    """,
    """

    foo {
      bar = [
        # ...
      ]
    }

    """),
  // 48
  FormatCase(
    """

    foo {
    bar = <<EOT
    Foo bar baz
    EOT
    }

    """,
    """

    foo {
      bar = <<EOT
    Foo bar baz
    EOT
    }

    """),
  // 49
  FormatCase(
    """

    foo {
    bar = <<-EOT
    Foo bar baz
    EOT
    }

    """,
    """

    foo {
      bar = <<-EOT
    Foo bar baz
    EOT
    }

    """),
  // 50
  FormatCase(
    """

    foo {
    bar = <<-EOT
      Foo bar baz
    EOT
    }

    """,
    """

    foo {
      bar = <<-EOT
      Foo bar baz
    EOT
    }

    """),
  // 51
  FormatCase(
    """

    foo {
    bar = <<-EOT
      blahblahblah = x
    EOT
    }

    """,
    """

    foo {
      bar = <<-EOT
      blahblahblah = x
    EOT
    }

    """),
  // 52
  FormatCase(
    """

    foo {
    bar = <<-EOT
      ${{ blahblahblah = x }}
    EOT
    }

    """,
    """

    foo {
      bar = <<-EOT
      ${ { blahblahblah = x } }
    EOT
    }

    """),
  // 53
  FormatCase(
    """

    foo {
      bar = <<-EOT
      ${a}${b}${ c } ${d}
    EOT
    }

    """,
    """

    foo {
      bar = <<-EOT
      ${a}${b}${c} ${d}
    EOT
    }

    """),
  // 54
  FormatCase(
    """

    foo {
    bar = <<EOT
    Foo bar baz
    EOT
    }

    baz {
    default="string"
    }

    """,
    """

    foo {
      bar = <<EOT
    Foo bar baz
    EOT
    }

    baz {
      default = "string"
    }

    """),
  // 55
  FormatCase(
    """

    foo {
    bar = <<EOT
    Foo bar baz
    EOT
    baz = <<EOT
    Foo bar baz
    EOT
    }

    bar {
    foo = "bar"
    }

    """,
    """

    foo {
      bar = <<EOT
    Foo bar baz
    EOT
      baz = <<EOT
    Foo bar baz
    EOT
    }

    bar {
      foo = "bar"
    }

    """),
  // 56
  FormatCase(
    """

    module "foo" {
    foo = <<EOF
    5
    EOF
    }

    module "x" {
    a = "b"
    abcde = "456"
    }
    """,
    """

    module "foo" {
      foo = <<EOF
    5
    EOF
    }

    module "x" {
      a     = "b"
      abcde = "456"
    }
    """),
  // 57
  FormatCase(
    "attr = provider::framework::example()",
    "attr = provider::framework::example()"),
  // 58
  FormatCase(
    "attr = provider :: framework :: example()",
    "attr = provider::framework::example()"),
  // 59: This is invalid syntax so formatting it with spaces does not have any
  // meaning other than to make the fact more visible.
  FormatCase(
    "attr = provider ::framework:: example()",
    "attr = provider::framework::example()"),
  // 60
  FormatCase(
    "attr = provider::+example()",
    "attr = provider:: + example()"),
]

@Suite struct HCLWriteFormatTests {
  @Test("TestFormat", arguments: formatCases.indices)
  func format(_ index: Int) {
    let test = formatCases[index]
    let got = String(decoding: HCLWrite.format(Array(test.input.utf8)), as: UTF8.self)
    #expect(got == test.want, "input:\n\(test.input)")
  }
}
