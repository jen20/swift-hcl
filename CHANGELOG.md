# Changelog

This file lists the changes present in each release of the package.

Releases follow [Semantic Versioning](https://semver.org). Before v1.0.0, no guarantees are made about source or binary stability.

## 0.2.0 - Unreleased

- Add support for WASM, with the Swift SDK for WASM from swift.org.
- Fix crashes on platforms where `Int` has 32 bits, such as `arm64_32` watchOS, with sets and with very large numbers.
- Fix wrong results on those platforms for large length bounds in MessagePack, and for large widths and argument numbers in `format`.

## 0.1.0 - 2026-12-21

Initial release containing:

- `Cty`: the types, values, conversions and functions of cty, with JSON and `Codable` support.
- `CtyStdlib`: the functions of the cty standard library.
- `CtyMessagePack`: the MessagePack encoding of cty values.
- `HCL`: the native syntax, the JSON syntax, diagnostics, specifications, and the decoding of Swift types.
- `HCLWrite`: the generation, editing and formatting of files.
- `HCLExtensions`: type expressions, dynamic blocks, `try` and `can`, user functions, and body transforms.
- `HCLTest`: mock bodies and expressions for tests.
- `HCLMacros`: the `@HCLDecodable` and `@HCLCodable` macros.
- `hclfmt`: a command line utility for formatting HCL files.
