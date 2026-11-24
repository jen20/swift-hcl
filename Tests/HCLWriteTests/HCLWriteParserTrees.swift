let parseCases: [TreeCase] = [
  TreeCase(
    "TestParse/#00",
    "",
    #"""
    Body
    """#),
  TreeCase(
    "TestParse/a_=_1_",
    "a = 1\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Tokens " 1"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/#_aye_aye_aye_a_=_1_",
    "# aye aye aye\na = 1\n",
    #"""
    Body
      Attribute
        comments "# aye aye aye\n"
        identifier "a"
        Tokens " ="
        Expression
          Tokens " 1"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_1_#_because_it_is_",
    "a = 1 # because it is\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Tokens " 1"
        comments " # because it is\n"
    """#),
  TreeCase(
    "TestParse/#_bee_bee_bee__b_=_1_",
    "# bee bee bee\n\nb = 1\n",
    #"""
    Body
      Tokens "# bee bee bee\n\n"
      Attribute
        comments
        identifier "b"
        Tokens " ="
        Expression
          Tokens " 1"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_(___1_+_2_)_b_=_3_",
    "a = (\n  1 + 2\n)\nb = 3\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Tokens " (\n  1 + 2\n)"
        comments
        Tokens "\n"
      Attribute
        comments
        identifier "b"
        Tokens " ="
        Expression
          Tokens " 3"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/b_{}_",
    "b {}\n",
    #"""
    Body
      Block
        comments
        identifier "b"
        blockLabels
        Tokens " {"
        Body
        Tokens "}"
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/b_label_{}_",
    "b label {}\n",
    #"""
    Body
      Block
        comments
        identifier "b"
        blockLabels
          identifier " label"
        Tokens " {"
        Body
        Tokens "}"
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/b_\"label\"_{}_",
    "b \"label\" {}\n",
    #"""
    Body
      Block
        comments
        identifier "b"
        blockLabels
          quoted " \"label\""
        Tokens " {"
        Body
        Tokens "}"
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/b_\"label1\"_/*_foo_*/_\"label2\"_{}_",
    "b \"label1\" /* foo */ \"label2\" {}\n",
    #"""
    Body
      Block
        comments
        identifier "b"
        blockLabels
          quoted " \"label1\""
          Tokens " /* foo */"
          quoted " \"label2\""
        Tokens " {"
        Body
        Tokens "}"
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/b_{___a_=_1_}_",
    "b {\n  a = 1\n}\n",
    #"""
    Body
      Block
        comments
        identifier "b"
        blockLabels
        Tokens " {"
        Body
          Tokens "\n"
          Attribute
            comments
            identifier "  a"
            Tokens " ="
            Expression
              Tokens " 1"
            comments
            Tokens "\n"
        Tokens "}"
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo_",
    "a = foo\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo.bar_",
    "a = foo.bar\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
            TraversalNameStep
              Tokens "."
              identifier "bar"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo[0]_",
    "a = foo[0]\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
            TraversalIndexStep
              Tokens "["
              number "0"
              Tokens "]"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo.0_",
    "a = foo.0\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
            TraversalIndexStep
              Tokens "."
              number "0"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo.*_",
    "a = foo.*\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens ".*"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo.*.bar_",
    "a = foo.*.bar\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens ".*.bar"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo[*]_",
    "a = foo[*]\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens "[*]"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo[*].bar_",
    "a = foo[*].bar\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens "[*].bar"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo[bar]_",
    "a = foo[bar]\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens "["
          Traversal
            TraversalNameStep
              identifier "bar"
          Tokens "]"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo[bar.baz]_",
    "a = foo[bar.baz]\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens "["
          Traversal
            TraversalNameStep
              identifier "bar"
            TraversalNameStep
              Tokens "."
              identifier "baz"
          Tokens "]"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_foo[bar].baz_",
    "a = foo[bar].baz\n",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          Traversal
            TraversalNameStep
              identifier " foo"
          Tokens "["
          Traversal
            TraversalNameStep
              identifier "bar"
          Tokens "].baz"
        comments
        Tokens "\n"
    """#),
  TreeCase(
    "TestParse/a_=_{_____hat_=_\"derby\",_(cat)_=_\"calico\"_}",
    "a = {\n\t\t\t\that = \"derby\", (cat) = \"calico\" }",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          ObjectConstructorExpression
            Tokens " {"
            ObjectConstructorItem
              Tokens "\n"
              ObjectConstructorKeyExpression
                identifier "    hat"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"derby\""
            ObjectConstructorItem
              Tokens ","
              ObjectConstructorKeyExpression
                Expression
                  Tokens " ("
                  Traversal
                    TraversalNameStep
                      identifier "cat"
                  Tokens ")"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"calico\""
            Tokens " }"
        comments
    """#),
  TreeCase(
    "TestParse/a_=_{_____hat_=_\"derby\"_//_a_fancy_hat___________(cat)_=_\"calico\"____}",
    "a = {\n\t\t\t\that = \"derby\" // a fancy hat\n\t\t   \t    (cat) = \"calico\"\n\t\t\t}",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          ObjectConstructorExpression
            Tokens " {"
            ObjectConstructorItem
              Tokens "\n"
              ObjectConstructorKeyExpression
                identifier "    hat"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"derby\""
            ObjectConstructorItem
              Tokens " // a fancy hat\n"
              ObjectConstructorKeyExpression
                Expression
                  Tokens "          ("
                  Traversal
                    TraversalNameStep
                      identifier "cat"
                  Tokens ")"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"calico\""
            Tokens "\n   }"
        comments
    """#),
  TreeCase(
    "TestParse/a_=_{___hat_=_{__style_=_\"derby\",__color_=_(variable)___},___cat_=_\"calico\"_}",
    "a = {\n  hat = {\n\tstyle = \"derby\",\n\tcolor = (variable)\n  },\n  cat = \"calico\"\n}",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          ObjectConstructorExpression
            Tokens " {"
            ObjectConstructorItem
              Tokens "\n"
              ObjectConstructorKeyExpression
                identifier "  hat"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  ObjectConstructorExpression
                    Tokens " {"
                    ObjectConstructorItem
                      Tokens "\n"
                      ObjectConstructorKeyExpression
                        identifier " style"
                      Tokens " ="
                      ObjectConstructorValue
                        Expression
                          quoted " \"derby\""
                    ObjectConstructorItem
                      Tokens ",\n"
                      ObjectConstructorKeyExpression
                        identifier " color"
                      Tokens " ="
                      ObjectConstructorValue
                        Expression
                          Tokens " ("
                          Traversal
                            TraversalNameStep
                              identifier "variable"
                          Tokens ")"
                    Tokens "\n  }"
            ObjectConstructorItem
              Tokens ",\n"
              ObjectConstructorKeyExpression
                identifier "  cat"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"calico\""
            Tokens "\n}"
        comments
    """#),
  TreeCase(
    "TestParse/zzz_=_{_____\"hat\"_=_\"derby\"_}",
    "zzz = {\n\t\t\t\t\"hat\" = \"derby\" }",
    #"""
    Body
      Attribute
        comments
        identifier "zzz"
        Tokens " ="
        Expression
          ObjectConstructorExpression
            Tokens " {"
            ObjectConstructorItem
              Tokens "\n"
              ObjectConstructorKeyExpression
                Expression
                  quoted "    \"hat\""
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"derby\""
            Tokens " }"
        comments
    """#),
  TreeCase(
    "TestParse/a_=_{_____hat.bat_=_\"derby\",_(cat)_=_\"calico\"_}",
    "a = {\n\t\t\t\that.bat = \"derby\", (cat) = \"calico\" }",
    #"""
    Body
      Attribute
        comments
        identifier "a"
        Tokens " ="
        Expression
          ObjectConstructorExpression
            Tokens " {"
            ObjectConstructorItem
              Tokens "\n"
              ObjectConstructorKeyExpression
                Expression
                  Traversal
                    TraversalNameStep
                      identifier "    hat"
                    TraversalNameStep
                      Tokens "."
                      identifier "bat"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"derby\""
            ObjectConstructorItem
              Tokens ","
              ObjectConstructorKeyExpression
                Expression
                  Tokens " ("
                  Traversal
                    TraversalNameStep
                      identifier "cat"
                  Tokens ")"
              Tokens " ="
              ObjectConstructorValue
                Expression
                  quoted " \"calico\""
            Tokens " }"
        comments
    """#),
  TreeCase(
    "TestParse/hats_=_join(\"_\",_[\"fedora\",_\"fez\"])",
    "hats = join(\" \", [\"fedora\", \"fez\"])",
    #"""
    Body
      Attribute
        comments
        identifier "hats"
        Tokens " ="
        Expression
          FunctionCallExpression
            Tokens " join("
            Expression
              quoted "\" \""
            Tokens ","
            Expression
              TupleConstructorExpression
                Tokens " ["
                Expression
                  quoted "\"fedora\""
                Tokens ","
                Expression
                  quoted " \"fez\""
                Tokens "]"
            Tokens ")"
        comments
    """#),
]

let parseExprCases: [TreeCase] = [
  TreeCase(
    "TestParseExpr/1",
    "1",
    #"""
    Expression
      Tokens "1"
    """#),
  TreeCase(
    "TestParseExpr/#_foo__1_#_bar",
    "# foo\n\n1\n# bar",
    #"""
    Expression
      Tokens "1"
    """#),
  TreeCase(
    "TestParseExpr/{_____hat.bat_=_\"derby\",_(cat)_=_\"calico\"_}",
    "{\n\t\t\t\that.bat = \"derby\", (cat) = \"calico\" }",
    #"""
    Expression
      ObjectConstructorExpression
        Tokens "{"
        ObjectConstructorItem
          Tokens "\n"
          ObjectConstructorKeyExpression
            Expression
              Traversal
                TraversalNameStep
                  identifier "    hat"
                TraversalNameStep
                  Tokens "."
                  identifier "bat"
          Tokens " ="
          ObjectConstructorValue
            Expression
              quoted " \"derby\""
        ObjectConstructorItem
          Tokens ","
          ObjectConstructorKeyExpression
            Expression
              Tokens " ("
              Traversal
                TraversalNameStep
                  identifier "cat"
              Tokens ")"
          Tokens " ="
          ObjectConstructorValue
            Expression
              quoted " \"calico\""
        Tokens " }"
    """#),
  TreeCase(
    "TestParseExpr/{_____hat_=_\"derby\"_//_a_fancy_hat_____(cat)_=_\"calico\"_____}",
    "{\n\t\t\t\that = \"derby\" // a fancy hat\n\t\t\t\t(cat) = \"calico\"\n\t\t\t }",
    #"""
    Expression
      ObjectConstructorExpression
        Tokens "{"
        ObjectConstructorItem
          Tokens "\n"
          ObjectConstructorKeyExpression
            identifier "    hat"
          Tokens " ="
          ObjectConstructorValue
            Expression
              quoted " \"derby\""
        ObjectConstructorItem
          Tokens " // a fancy hat\n"
          ObjectConstructorKeyExpression
            Expression
              Tokens "    ("
              Traversal
                TraversalNameStep
                  identifier "cat"
              Tokens ")"
          Tokens " ="
          ObjectConstructorValue
            Expression
              quoted " \"calico\""
        Tokens "\n    }"
    """#),
  TreeCase(
    "TestParseExpr/{___hat_=_{__style_=_\"derby\",__color_=_(variable)___},___cat_=_\"calico\"_}",
    "{\n  hat = {\n\tstyle = \"derby\",\n\tcolor = (variable)\n  },\n  cat = \"calico\"\n}",
    #"""
    Expression
      ObjectConstructorExpression
        Tokens "{"
        ObjectConstructorItem
          Tokens "\n"
          ObjectConstructorKeyExpression
            identifier "  hat"
          Tokens " ="
          ObjectConstructorValue
            Expression
              ObjectConstructorExpression
                Tokens " {"
                ObjectConstructorItem
                  Tokens "\n"
                  ObjectConstructorKeyExpression
                    identifier " style"
                  Tokens " ="
                  ObjectConstructorValue
                    Expression
                      quoted " \"derby\""
                ObjectConstructorItem
                  Tokens ",\n"
                  ObjectConstructorKeyExpression
                    identifier " color"
                  Tokens " ="
                  ObjectConstructorValue
                    Expression
                      Tokens " ("
                      Traversal
                        TraversalNameStep
                          identifier "variable"
                      Tokens ")"
                Tokens "\n  }"
        ObjectConstructorItem
          Tokens ",\n"
          ObjectConstructorKeyExpression
            identifier "  cat"
          Tokens " ="
          ObjectConstructorValue
            Expression
              quoted " \"calico\""
        Tokens "\n}"
    """#),
  TreeCase(
    "TestParseExpr/{_____\"hat\"_=_\"derby\"_}",
    "{\n\t\t\t\t\"hat\" = \"derby\" }",
    #"""
    Expression
      ObjectConstructorExpression
        Tokens "{"
        ObjectConstructorItem
          Tokens "\n"
          ObjectConstructorKeyExpression
            Expression
              quoted "    \"hat\""
          Tokens " ="
          ObjectConstructorValue
            Expression
              quoted " \"derby\""
        Tokens " }"
    """#),
]
