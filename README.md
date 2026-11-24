# `swift-hcl`

`swift-hcl` is a Swift implementation of the [HashiCorp Configuration Language](https://github.com/hashicorp/hcl) (HCL) and of [cty](https://github.com/zclconf/go-cty), the type system that HCL uses.

It matches the behavior of the Go reference implementation of HCL.

`swift-hcl` is an independent project, not affiliated with or endorsed by HashiCorp or (latterly) IBM.

## Requirements

Swift 6.2 or later, on macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, or Linux.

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
| `HCLMacros`      | Macros that write `HCLDecodable` conformances (depends on `swift-syntax`)           |

## License

The original parts of `swift-hcl` are licensed under the Mozilla Public License, version 2.0 - see [LICENSE](LICENSE).
Some code is derived from other projects, and is covered by [NOTICE](NOTICE).
