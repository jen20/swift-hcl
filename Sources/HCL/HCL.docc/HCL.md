# ``HCL``

Read configuration files in HCL, and turn them into Swift values.

## Overview

HCL has two syntaxes: the native syntax, for people, and a JSON syntax, for programs. Both give an ``HCLBody``, which holds attributes and blocks. The rest of the module works in the same way for both.

To read a file into your own type, conform the type to ``HCLDecodable`` and use an ``HCLDecoder``:

```swift
struct Service: HCLDecodable {
  let image: String

  static var hclFields: [HCLField<Self>] {
    [.attribute("image", \.image)]
  }

  init(from fields: HCLDecodedFields<Self>) {
    image = fields[\.image]
  }
}

let service = try HCLDecoder().decode(Service.self, contentsOf: "service.hcl")
```

The `HCLMacros` module writes this conformance for you.

If you do not know the fields before the program runs, describe them with an ``HCLSpec``. It gives a `CtyValue`. For full control, ask a body for its content with an ``HCLBodySchema``.

An operation that can find several problems returns an ``HCLResult``: a value, and all the diagnostics. Show the diagnostics with an ``HCLDiagnosticTextWriter``.

## Topics

### Decode Swift types

- ``HCLDecoder``
- ``HCLDecodable``
- ``HCLCodable``
- ``HCLField``
- ``HCLCodableField``
- ``HCLTypedField``
- ``HCLDecodedFields``
- ``HCLBlockList``
- ``HCLDecodingError``
- ``HCLEncodingError``

### Parse files

- ``HCLParser``
- ``HCLFile``
- ``HCLFileSyntax``
- ``HCLSyntax``
- ``HCLJSON``

### Read bodies

- ``HCLBody``
- ``HCLBodySchema``
- ``HCLBodyContent``
- ``HCLPartial``
- ``HCLAttribute``
- ``HCLBlock``
- ``HCLMergedBody``

### Evaluate expressions

- ``HCLExpression``
- ``HCLEvaluationContext``
- ``HCLConstantExpression``
- ``HCLTraversal``
- ``HCLRelativeTraversal``

### Decode with a specification

- ``HCLSpec``

### Show diagnostics

- ``HCLResult``
- ``HCLDiagnostics``
- ``HCLDiagnostic``
- ``HCLDiagnosticTextWriter``
- ``HCLRange``
- ``HCLPosition``
