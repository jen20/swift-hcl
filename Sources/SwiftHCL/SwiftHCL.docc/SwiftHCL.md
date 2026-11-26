# ``SwiftHCL``

A Swift implementation of HCL and cty.

## Overview

`swift-hcl` is a Swift implementation of the [HashiCorp Configuration Language](https://github.com/hashicorp/hcl) (HCL) and [cty](https://github.com/zclconf/go-cty), the type system HCL uses. It matches the behavior of `github.com/hashicorp/hcl/v2` (commit `94e232b58b12531a80299e3aa7566f345e17c21b`) and `github.com/zclconf/go-cty` (`v1.19.0`), except for the [differences from the Go libraries](https://github.com/jen20/swift-hcl#differences-from-the-go-libraries) documented in the README. The text of errors and diagnostics can differ from the Go libraries, and it can change in any release.

Each module covers a distinct area and has its own documentation. Link only the modules your target needs: start with `HCL` to parse and decode configuration files, and add `HCLMacros` only if you want the `@HCLDecodable` and `@HCLCodable` macros (which pull in `swift-syntax`).

See the [README](https://github.com/jen20/swift-hcl#readme) for installation instructions and usage examples.

## Modules

- [`HCL`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/hcl): Native syntax, JSON syntax, diagnostics, and typed decoding.
- [`HCLMacros`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/hclmacros): Macros that generate `HCLDecodable` and `HCLCodable` conformances, for decoding and encoding.
- [`HCLWrite`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/hclwrite): Native syntax AST generation, editing, formatting, and typed encoding.
- [`HCLExtensions`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/hclextensions): HCL extensions (type expressions, dynamic blocks, `try`, user functions, and transforms).
- [`HCLTest`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/hcltest): Test helpers and mock types for HCL.
- [`Cty`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/cty): cty types, values, conversions, functions, `Codable` bridging, and JSON encoding.
- [`CtyStdlib`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/ctystdlib): cty standard library functions.
- [`CtyMessagePack`](https://swiftpackageindex.com/jen20/swift-hcl/documentation/ctymessagepack): MessagePack encoding and decoding for cty values.
