# `swift-hcl`

`swift-hcl` is a Swift implementation of the [HashiCorp Configuration Language](https://github.com/hashicorp/hcl) (HCL) and of [cty](https://github.com/zclconf/go-cty), the type system that HCL uses.

It matches the behavior of the Go reference implementation of HCL.

`swift-hcl` is an independent project, not affiliated with or endorsed by HashiCorp or (latterly) IBM.

## Requirements

Swift 6.2 or later, on macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, or Linux.

## Installation

Add `swift-hcl` to `Package.swift`. Then add the modules that your target uses to the dependencies of the target:

```swift
dependencies: [
  .package(url: "https://github.com/jen20/swift-hcl.git", from: "0.1.0"),
],
targets: [
  .target(
    name: "MyApp",
    dependencies: [
      .product(name: "CtyStdlib", package: "swift-hcl"),
      .product(name: "HCL", package: "swift-hcl"),
      .product(name: "HCLMacros", package: "swift-hcl"),
    ]
  ),
]
```

`HCLMacros` is optional. It supplies the `@HCLDecodable` macro, which writes the decoding code for your Swift types, and the `@HCLCodable` macro, which also writes the encoding code. For an example, see [Decode an HCL file into Swift types](#decode-an-hcl-file-into-swift-types).

`HCLMacros` depends on [`swift-syntax`](https://github.com/swiftlang/swift-syntax), which makes clean builds much slower. If you want faster builds and don't have other uses for `swift-syntax`, you can implement the protocol conformances yourself - there's an example below.

## Decode an HCL file into Swift types

This configuration file has one attribute and two `service` blocks. It uses externally-supplied variables and a function call:

```hcl
name = upper(env)

service "web" {
  image    = "nginx:${version}"
  replicas = 3
  port     = 8080
}

service "worker" {
  image = "worker:${version}"
}
```

To decode this into Swift, add `@HCLDecodable` to structs mirroring the layout. Then add a field macro to each stored property to connect it to an HCL attribute, block, or label:

```swift
import CtyStdlib
import HCL
import HCLMacros

@HCLDecodable
struct Config {
  @HCLAttribute let name: String
  @HCLBlock("service") let services: [Service]
}

@HCLDecodable
struct Service {
  @HCLLabel let name: String
  @HCLAttribute let image: String
  @HCLAttribute(default: 1) let replicas: Int
  @HCLAttribute let port: Int?
}

let context = HCLEvaluationContext(
  variables: [
    "env": "production",
    "version": "1.27",
  ],
  functions: [
    "upper": .upper
  ]
)

let config = try HCLDecoder(context: context).decode(Config.self, contentsOf: "app.hcl")

print(config.name)                 // PRODUCTION
print(config.services[0].replicas) // 3
print(config.services[1].replicas) // 1
print(config.services[1].port)     // nil
```

`HCLEvaluationContext` holds the variables and functions that expressions can use.  A configuration can call only the functions that you put into the context. `CtyStdlib` contains implementations of the functions that are in the `cty` standard library - though not all of the functions you'll know from tools like Terraform which supplement that.

Each field macro uses the name of the property as the HCL name. To use a different HCL name, give it as an argument. For example, `@HCLBlock("service")` connects the `services` property to `service` blocks.

If the configuration does not contain an attribute or block, the declaration of the property sets the value:

| Declaration                                    | Default value if the configuration is missing the field    |
| ---------------------------------------------- | ---------------------------------------------------------- |
| `@HCLAttribute let image: String`              | Decoding fails with "Missing required argument".           |
| `@HCLAttribute let port: Int?`                 | `nil`                                                      |
| `@HCLAttribute(default: 1) let replicas: Int`  | `1`                                                        |
| `@HCLBlock("service") let services: [Service]` | An empty array                                             |

The macro writes an `init(from:)` that sets every property, so properties can be defined with `let`.

`HCLDecoder.decode(_:contentsOf:)` uses the file extension to select the parser. It parses a `.hcl` file as native HCL syntax and a `.json` file as HCL JSON syntax. For other extensions, it reports "Unsupported file format".

### Decode without macros

If you do not use `HCLMacros`, conform your type to `HCLDecodable` yourself. List the fields in `hclFields`. In `init(from:)`, read the decoded value of each field by its key path:

```swift
struct Listener: HCLDecodable {
  let protocolName: String
  let port: Int

  static var hclFields: [HCLField<Self>] {
    [
      .attribute("protocol", \.protocolName),
      .attribute("port", \.port),
    ]
  }

  init(from fields: HCLDecodedFields<Self>) {
    protocolName = fields[\.protocolName]
    port = fields[\.port]
  }
}
```

Decoding reads all the fields and collects all the diagnostics (the errors and warnings about the configuration). If there are errors, it does not call `init(from:)`. Your `init(from:)` can throw `HCLDiagnostics` to reject values that are not valid together - for example, rejecting a value for `min_port` that is greater than `max_port`.

## Show diagnostics

If decoding produces errors, the decoder throws an `HCLDecodingError`. It holds the diagnostics and the parsed files. To show each error with the lines of the file that caused it, give both to `HCLDiagnosticTextWriter`:

```swift
do {
  let config = try HCLDecoder(context: context).decode(Config.self, contentsOf: "app.hcl")
} catch {
  let writer = HCLDiagnosticTextWriter(files: error.files, width: 78)
  print(writer.text(for: error.diagnostics))
}
```

To do the steps yourself, parse and decode in two steps. Then give the diagnostics to `HCLDiagnosticTextWriter`.

Each step returns an `HCLResult`, which holds a value and its diagnostics. If `HCLDecoder.decode(_:from:)` finds errors, its value is `nil`:

```swift
import Foundation

let source = try String(contentsOfFile: "app.hcl", encoding: .utf8)
let parsed = HCLSyntax.parseConfiguration(source, filename: "app.hcl")
let decoded = HCLDecoder(context: context).decode(Config.self, from: parsed.value.body)
let diagnostics = parsed.diagnostics + decoded.diagnostics

if diagnostics.hasErrors {
  let writer = HCLDiagnosticTextWriter(files: ["app.hcl": parsed.value], width: 78)
  print(writer.text(for: diagnostics))
}
```

If the file contains a misspelled variable name, the writer gives this output:

```text
Error: Unknown variable

  on app.hcl line 4, in service "web":
   4:   image    = "nginx:${versoin}"

There is no variable named "versoin". Did you mean "version"?

Error: Unsuitable value type

  on app.hcl line 4, in service "web":
   4:   image    = "nginx:${versoin}"

Unsuitable value: value must be known
```

The second error is a result of the first: the value of `image` is unknown, and a `String` cannot hold an unknown value.

If you do not need the warnings or a partial value, call `get()` on the result. It returns the value, or throws the diagnostics if there are errors.

## Evaluate an expression

This example parses one expression and evaluates it with the `context` from the first example:

```swift
let expression = try HCLSyntax.parseExpression(
  #"upper(env) == "PRODUCTION""#, filename: "<expr>"
).get()
let value = try expression.evaluate(in: context).get()

print(value) // true
```

The `variables` property of an expression lists the variables that the expression uses, such as `env`. You can use this list to create an `HCLEvaluationContext` with only the variable values needed for evaluating the expression.

## Write and format configuration files

`HCLWrite` creates and edits files in native HCL syntax. When it edits a file, it keeps the comments and layout that are already in the file. This example creates a new file:

```swift
import HCLWrite

let file = HCLWrite.File()
try file.body.setAttribute("name", value: "app")
let web = file.body.appendBlock(type: "service", labels: ["web"])
try web.body.setAttribute("image", value: "nginx:1.27")
try web.body.setAttribute("replicas", value: 3)

print(file)
```

The output is:

```hcl
name = "app"
service "web" {
  image    = "nginx:1.27"
  replicas = 3
}
```

`HCLEncoder.encode(_:into:)` replaces the contents of an `HCLWrite.Body` with the attributes and blocks of an `HCLCodable` value. It throws an encoding error if a value has no native HCL literal, an emitted attribute or block type name is invalid, or a `remainingBody` field supplies an attribute declared by the type, even when that attribute's value is `nil`. `HCLEncoder.encode(_:asBlock:)` makes a new `HCLWrite.Block` from an `HCLCodable` value. `HCLWrite.format(_:)` formats HCL source bytes in the standard HCL style.

Use a file and its nodes from one task at a time, because they are classes that you can change. The tokens, and the bytes that `file.bytes` returns, are values. You can give them to other tasks.

A type that encodes conforms to `HCLCodable` and lists its fields as `HCLCodableField` values, or uses `@HCLCodable` in place of `@HCLDecodable`. The value of each attribute must be `Encodable` as well as `Decodable`, and the type of each block must be `HCLCodable`. Otherwise the type does not compile. A type that only decodes can hold values that are not `Encodable`.

### Format files from the command line

The package also has a command, `hclfmt`, that formats files. This prints the result:

```sh
swift run hclfmt main.hcl
```

Add `--write` to change the file. With `--list`, the command prints the names of the files that it would change, and exits with status 3 if there are any. Use that in a check before a merge.

## Modules

| Module           | Contents                                                                            |
| ---------------- | ----------------------------------------------------------------------------------- |
| `Cty`            | cty types, values, conversions, functions, `Codable` bridging, and JSON encoding    |
| `CtyStdlib`      | The cty standard library functions                                                  |
| `CtyMessagePack` | MessagePack encoding and decoding for cty values                                    |
| `HCL`            | Native syntax, JSON syntax, diagnostics, and typed decoding                         |
| `HCLWrite`       | Generation, editing, and formatting of native syntax, and typed encoding            |
| `HCLExtensions`  | HCL extensions: type expressions, dynamic blocks, `try`, user functions, transforms |
| `HCLTest`        | Test helpers and mock types for HCL                                                 |
| `HCLMacros`      | Macros that write decoding and encoding conformances (depends on `swift-syntax`)    |

## License

The original parts of `swift-hcl` are licensed under the Mozilla Public License, version 2.0 - see [LICENSE](LICENSE).
Some code is derived from other projects, and is covered by [NOTICE](NOTICE).
