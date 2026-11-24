// swift-tools-version: 6.2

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
  ],
  targets: [
    .target(name: "Cty"),
    .target(name: "CtyStdlib", dependencies: ["Cty"]),
    .target(name: "CtyMessagePack", dependencies: ["Cty"]),
    .target(name: "HCL", dependencies: ["Cty", "CtyStdlib"]),
    .target(name: "HCLWrite", dependencies: ["HCL", "Cty"]),
    .target(name: "HCLExtensions", dependencies: ["HCL", "Cty"]),
    .target(name: "HCLTest", dependencies: ["HCL", "Cty"]),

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
      name: "HCLExtensionsTests",
      dependencies: ["HCLExtensions", "HCL", "Cty", "CtyStdlib", "HCLTest", "TestSupport"]),
  ]
)
