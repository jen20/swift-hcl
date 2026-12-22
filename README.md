# `swift-hcl`

`swift-hcl` is a Swift implementation of the [HashiCorp Configuration Language](https://github.com/hashicorp/hcl) (HCL) and of [cty](https://github.com/zclconf/go-cty), the type system that HCL uses.

It matches the behavior of the Go reference implementation of HCL, except for the [differences](#differences-from-the-go-libraries) noted below.

`swift-hcl` is an independent project, not affiliated with or endorsed by HashiCorp or (latterly) IBM.

## Requirements

Swift 6.2 or later, on macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, Linux, or WASM.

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

## Differences from the Go libraries

Some behavior of `swift-hcl` is different from Go HCL and `go-cty`. Some of these differences are intentional. Others come from the platform.

### Text of errors and diagnostics

An input that is an error in Go is an error in `swift-hcl`, at the same source range. The text of the message can be different, and it can change in any release. Do not use the text of a diagnostic in control flow.

### Regular expressions

By default, `CtyFunction.regex`, `CtyFunction.regexAll`, and `CtyFunction.regexReplace` accept patterns in the Swift `Regex` syntax. The `go-cty` functions accept patterns in RE2 syntax, the regular expression syntax of Go. Some patterns give different results in the two syntaxes.

The time to match also differs. RE2 matches in linear time. Swift `Regex` searches with backtracking, so some patterns take a time that grows exponentially with the length of the string. If people that you do not trust write the configuration, use a different engine, or do not offer these functions.

To use a different engine, make the functions with `regex(engine:)`, `regexAll(engine:)`, and `regexReplace(engine:)`.

### Unicode versions

cty converts strings to Unicode Normalization Form C (NFC) with Foundation. `swift-hcl` counts characters as Swift `Character` values (grapheme clusters, the characters that a reader sees). It uses these counts for columns in diagnostics and in string functions such as `CtyFunction.stringLength` and `CtyFunction.substring`.

Foundation and the Swift runtime can use a different Unicode version from the Go toolchain. On Apple platforms, the operating system supplies the Swift runtime. On Linux, the Swift toolchain supplies it. Because of this, the results for some unusual characters can be different.

### Attribute names with equivalent Unicode forms

Swift dictionaries compare string keys by canonical equivalence (two Unicode encodings of the same text are equal). Thus `swift-hcl` treats an attribute named `"é"` in NFC and an attribute named `"é"` in NFD as the same attribute, and reports "Attribute redefined". Go HCL compares the raw UTF-8 bytes, so it treats them as two different attributes.

### Identifiers

The native syntax scanner uses the `ID_Start` and `ID_Continue` properties of the Swift runtime to find identifiers. Go HCL uses byte-range tables for Unicode 17.0 that are built into the library. On older runtimes, such as macOS 15 and iOS 18, `swift-hcl` can reject letters that newer Unicode versions added.

The Go HCL tables also accept some invalid UTF-8 sequences in identifiers. For example, Go HCL parses the bytes `61 C4 20 3D 20 31` (`a`, byte `0xC4`, space, `= 1`) as an attribute named `61 C4 20`. `swift-hcl` reports "Invalid character encoding".

### Multi-line strings in generated source

Go HCL always writes a string value as a quoted string with `\n` escapes. If a string meets all of these conditions, `HCLWrite.TokenSequence(literal:)` writes it as a heredoc (a multi-line string block):

- It has two or more lines.
- It ends with `\n`.
- It contains only `\n`, `\t`, and printable characters. Printable characters are Unicode letters, marks, numbers, punctuation, symbols, and the ASCII space. Non-ASCII whitespace, format characters, and control characters are not printable.

The APIs that use `TokenSequence(literal:)`, such as `HCLWrite.Expression(literal:)` and `setAttribute(_:value:)`, do the same. Both forms parse back to the same value. If source code cannot represent a value, such as an unknown value or a capsule, these APIs throw a `CtyPathError`. Go HCL panics.

### Formatting when reading the bytes of a file

In Go HCL, `File.Bytes` formats the tokens of the tree in place, so the read also changes the spaces in the file. In `swift-hcl`, `HCLWrite.Token` is a value, and `HCLWrite.File.bytes` formats a copy. The tree keeps its spaces until you change it.

### Nesting limits

`swift-hcl` does not have the JSON nesting limit of `go-cty` (which is inherited from the JSON decoder in the Go standard library). Typed decoding sets a default limit on block depth for some types. Go HCL has no such limit.

#### Block depth in typed decoding

`HCLDecoder` keeps the pending work on the heap instead of the system stack (the fixed memory area that holds the function calls of a thread). Thus decoding itself works at any depth.

If a Swift type contains an array or an optional of itself, the decoded value nests as deep as the input. The Swift runtime releases a nested value with one function call for each level, on the system stack. A Swift thread has a fixed stack size. On macOS, a secondary thread has 512 KiB. Thus the release of a value that is nested thousands of levels deep can crash the program with a stack overflow. Go has no such problem, because its garbage collector does not use the stack to free memory.

To prevent this crash, `HCLDecoder` sets a default limit of 128 levels (`HCLDecoder.defaultMaximumBlockDepth`) for such a type. A block nested deeper than the limit gives the error "Block nested too deeply", and decoding gives no value. The check uses the types of the fields, not the decoded values.

For a type that contains a list of itself, use `HCLBlockList` in place of an array. `HCLBlockList` is a collection that releases its elements from a queue on the heap. Thus its release uses the same amount of system stack at any depth. A type that contains itself only through `HCLBlockList` fields gets no default limit. It decodes blocks nested to any depth, as Go HCL does:

```swift
@HCLDecodable
struct Module {
  @HCLLabel let name: String
  @HCLBlock("module") let modules: HCLBlockList<Module>
}
```

To set a different limit, pass `maximumBlockDepth`. To allow any depth, pass `Int.max`:

```swift
let result = HCLDecoder(context: context, maximumBlockDepth: 100).decode(Config.self, from: file.body)
```

#### JSON nesting in cty values

`go-cty` rejects JSON input that is nested more than 10,000 levels deep. `CtyValue(json:)` accepts JSON input at any depth.

The `go-cty` limit comes from the Go `encoding/json` package, which `go-cty` uses to read JSON - but this may serve as a "last defense" against very large memory allocations when dealing with adversarial user input. Ensure you protect against this (probably much earlier in the processing pipeline than here)!

### Invalid UTF-8 in strings

A Swift string always holds valid Unicode. Thus `swift-hcl` replaces invalid UTF-8 bytes with `U+FFFD` in HCL string literals and in MessagePack strings. The Go libraries keep the raw bytes.

### Partial results of typed decoding

If decoding finds an error, `HCLDecoder` gives no value. Go `gohcl` leaves the fields that it decoded in the struct of the caller.

### Evaluation contexts

`HCLEvaluationContext` is a value type. When you make a child context, the child keeps a copy of the parent at that moment. In Go HCL, a child context sees later changes to its parent.

### Equality of custom decode capsules

`HCLCustomDecode` expression and closure capsules (cty values that wrap a Swift value) compare by identity, not by their contents.

### Object keys in generated source

`HCLWrite` writes the object key `for` in quotes. Without quotes, an object that starts with this key reads as a `for` expression. Go `hclwrite` writes it without quotes, and can produce syntactically invalid HCL as a result.

When you edit an object, `HCLWrite` finds a key by canonical equivalence, as Swift compares strings. Go `hclwrite` compares the bytes.

### Corrected tree edits

Three edits of the syntax tree in Go `hclwrite` leave the tree in a wrong state: `ReplaceWith` on a node, the insertion of a node at the start of a list, and `Body.Clear`. These edits are correct in `HCLWrite`.

### Removing newlines before blocks

`HCLWrite.Body.removeNewline(before:)` keeps the trailing newline of the item before the block. Go HCL removes all the newlines before the block.

### Argument errors

The index of a `CtyFunction.ArgumentError` always counts from the first argument of the call. If a variadic argument has the wrong type, `go-cty` counts from the first variadic argument. Thus a diagnostic of `swift-hcl` names the correct parameter and source range for this error, and Go HCL can name a different argument.

### Path sets

`CtyPathSet` compares the keys of paths by raw equality, so a path with an unknown key is equal to the same path. In the Go `cty.PathSet`, a path with an unknown key matches no path, not even itself. `CtyPathSet` gives its paths in the order in which they were added. The order in Go is not defined.

### Grapheme clusters in JSON strings

A quote or a backslash in a JSON string is always a character of its own. Go HCL reads a whole grapheme cluster at a time, so a character such as U+0600 hides a quote or a backslash after it, and a valid file gives an error.

### Structural types in MessagePack

`CtyMessagePack` throws an error for an empty array where a tuple with elements is required, and for an empty map where an object with attributes is required. It also throws an error for an object that has the same attribute twice. `go-cty` accepts these inputs and returns a value of another type.

### Length of an unknown set product

If an input of `CtyFunction.setProduct` can be empty, the unknown result can be empty too. `go-cty` says that the result has at least one element.

### Dynamic block diagnostics

The remaining body of `partialContent(matching:)` on a body with dynamic blocks does not repeat the errors for blocks of the types that the call took, such as a block with the wrong number of labels. Go `dynblock` gives these errors again. The attributes of the remaining body do not include the ones that the call took. Go `dynblock` returns them again. A dynamic block of a type that the schema does not name gives "Unsupported block type" with a suggestion of a close type name, as a static block does. Go `dynblock` gives no suggestion.

### Errors instead of panics

Some invalid operations cause a panic in Go. In `swift-hcl`, these operations throw an error or return an unknown value. Examples are:

- Integer overflow in `CtyFunction.setProduct`
- Elements of different types in a collection that `CtyMessagePack` decodes
- `CtyFunction.int` of an infinity
- Marked keys in `HCLJSON` objects
- Invalid dynamic-typed collections in the JSON of cty values
- Adding or subtracting infinities that give no number, in `CtyValue.adding(_:)` and `CtyValue.subtracting(_:)`
- Multiplying zero by infinity, and dividing zero by zero or infinity by infinity, in `CtyValue.multiplied(by:)` and `CtyValue.divided(by:)`
- Modulo with an infinity that gives no number, in `CtyValue.truncatingRemainder(dividingBy:)`. Where Go fails with a nil pointer dereference, the error says that the dividend is infinite.
- An attribute value that does not convert to its cty type in `HCLEncoder.encode(_:into:)`
- No elements, or elements of different types, in `CtyValue.list(_:)`, `CtyValue.map(_:)` and `CtyValue.set(_:)`. These constructors take the element type from the elements. To make a collection that can be empty, use `CtyValue.list(of:_:)`, `CtyValue.map(of:_:)` or `CtyValue.set(of:_:)`, which take the element type.
- A transform in `CtyValue.transformed(_:)` that gives the elements of a list, map or set different types. The error is a `CtyPathError` at the path of the collection.
- Values of different types in the `HCLSpec` values for block attributes, block lists, block sets and block maps, such as a custom expression decoder that gives a value of another type. The result is an error diagnostic.
- Element values of different types in `HCLMockListExpression`. The result is an error diagnostic.

`CtyMessagePack` also throws an error for a map key that is not a string. `go-cty` loses this error and continues.

It is considered a critical bug for `swift-hcl` to crash your program.

## License

The original parts of `swift-hcl` are licensed under the Mozilla Public License, version 2.0 - see [LICENSE](LICENSE).
Some code is derived from other projects, and is covered by [NOTICE](NOTICE).
