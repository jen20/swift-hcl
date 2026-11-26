// swift-tools-version: 6.2

import CompilerPluginSupport
import PackageDescription

let package = Package(
  name: "swift-hcl",
  platforms: [
    .macOS(.v15),
    .iOS(.v18),
    .tvOS(.v18),
    .watchOS(.v11),
    .visionOS(.v2),
  ],
  products: [
    .library(name: "Cty", targets: ["Cty"]),
    .library(name: "CtyStdlib", targets: ["CtyStdlib"]),
    .library(name: "CtyMessagePack", targets: ["CtyMessagePack"]),
    .library(name: "HCL", targets: ["HCL"]),
    .library(name: "HCLWrite", targets: ["HCLWrite"]),
    .library(name: "HCLExtensions", targets: ["HCLExtensions"]),
    .library(name: "HCLTest", targets: ["HCLTest"]),
    .library(name: "HCLMacros", targets: ["HCLMacros"]),
    .executable(name: "hclfmt", targets: ["hclfmt"]),
  ],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-syntax.git", "602.0.0"..<"605.0.0")
  ],
  targets: [
    .target(name: "Cty"),
    .target(name: "CtyStdlib", dependencies: ["Cty"]),
    .target(name: "CtyMessagePack", dependencies: ["Cty"]),
    .target(name: "HCL", dependencies: ["Cty", "CtyStdlib"]),
    .target(name: "HCLWrite", dependencies: ["HCL", "Cty"]),
    .target(name: "HCLExtensions", dependencies: ["HCL", "Cty"]),
    .target(name: "HCLTest", dependencies: ["HCL", "Cty"]),
    .target(name: "HCLMacros", dependencies: ["HCL", "HCLMacrosPlugin"]),
    .macro(
      name: "HCLMacrosPlugin",
      dependencies: [
        .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
        .product(name: "SwiftDiagnostics", package: "swift-syntax"),
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
      ]
    ),

    // The command that formats HCL files. Its code is in a library target,
    // because a test on Linux cannot import an executable target.
    .target(name: "HCLFormatCommand", dependencies: ["HCL", "HCLWrite"]),
    .executableTarget(name: "hclfmt", dependencies: ["HCLFormatCommand"]),

    // Package overview named in .spi.yml.
    .target(name: "SwiftHCL"),

    .target(name: "TestSupport", dependencies: ["HCL"], path: "Tests/TestSupport"),
    .testTarget(name: "CtyTests", dependencies: ["Cty", "TestSupport"]),
    .testTarget(
      name: "CtyMessagePackTests", dependencies: ["CtyMessagePack", "Cty", "TestSupport"]),
    .testTarget(name: "CtyStdlibTests", dependencies: ["CtyStdlib", "Cty", "TestSupport"]),
    .testTarget(
      name: "HCLTests",
      dependencies: ["HCL", "HCLExtensions", "HCLTest", "Cty", "CtyStdlib", "TestSupport"]),
    .testTarget(name: "HCLTestTests", dependencies: ["HCLTest", "HCL", "Cty", "TestSupport"]),
    .testTarget(
      name: "FuzzTests",
      dependencies: ["HCL", "HCLWrite", "Cty", "CtyMessagePack", "CtyStdlib", "TestSupport"]),
    .testTarget(
      name: "HCLExtensionsTests",
      dependencies: ["HCLExtensions", "HCL", "Cty", "CtyStdlib", "HCLTest", "TestSupport"]),
    .testTarget(
      name: "HCLWriteTests", dependencies: ["HCLWrite", "HCL", "Cty", "CtyStdlib", "TestSupport"]),
    .testTarget(name: "HCLFormatCommandTests", dependencies: ["HCLFormatCommand"]),
    .testTarget(
      name: "HCLMacrosTests",
      dependencies: [
        "HCLMacros", "HCL", "HCLWrite", "Cty", "CtyStdlib", "CtyMessagePack", "TestSupport",
      ]),
    .testTarget(
      name: "HCLMacrosPluginTests",
      dependencies: [
        "HCLMacrosPlugin",
        .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
      ]
    ),
  ]
)
