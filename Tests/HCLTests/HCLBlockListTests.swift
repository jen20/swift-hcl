// HCLBlockList: its collection behavior, its release without recursion,
// and the default depth limit of decodeBody for types that contain
// themselves.

import Foundation
import TestSupport
import Testing

@testable import HCL

/// A tree whose children release without recursion.
private struct SafeTree: Sendable {
  var name = ""
  var children: HCLBlockList<SafeTree> = []
}

extension SafeTree: HCLDecodable {
  static var hclFields: [HCLField<Self>] {
    [.attribute("name", \.name, default: ""), .block("a", \.children)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    children = fields[\.children]
  }
}

/// A tree whose children are an array, so its release recurses.
private struct ArrayTree: Sendable {
  var children: [ArrayTree] = []
}

extension ArrayTree: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("a", \.children)] }
  init(from fields: HCLDecodedFields<Self>) { children = fields[\.children] }
}

/// Two types that contain each other, with an HCLBlockList on one side.
private struct MixedA {
  var b: HCLBlockList<MixedB>
}

extension MixedA: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("b", \.b)] }
  init(from fields: HCLDecodedFields<Self>) { b = fields[\.b] }
}

private struct MixedB {
  var a: [MixedA]
}

extension MixedB: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("a", \.a)] }
  init(from fields: HCLDecodedFields<Self>) { a = fields[\.a] }
}

/// A type that reaches ArrayTree through an HCLBlockList. ArrayTree
/// contains itself through an array, so this type needs a limit too.
private struct ReachesArrayTree {
  var trees: HCLBlockList<ArrayTree>
}

extension ReachesArrayTree: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("tree", \.trees)] }
  init(from fields: HCLDecodedFields<Self>) { trees = fields[\.trees] }
}

/// A type that contains itself through the decoded type of its body.
private struct ThroughBody {
  var inner: BodyHolder
}

extension ThroughBody: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.body(\.inner)] }
  init(from fields: HCLDecodedFields<Self>) { inner = fields[\.inner] }
}

private struct BodyHolder {
  var next: [ThroughBody]
}

extension BodyHolder: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("next", \.next)] }
  init(from fields: HCLDecodedFields<Self>) { next = fields[\.next] }
}

/// A type that does not contain itself.
private struct Flat {
  var blocks: [SafeTree]
}

extension Flat: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("a", \.blocks)] }
  init(from fields: HCLDecodedFields<Self>) { blocks = fields[\.blocks] }
}

private func parse(_ source: String) -> any HCLBody {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "test.hcl")
    .pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  return file.body
}

private func nested(_ depth: Int, leaf: String = "") -> String {
  String(repeating: "a {\n", count: depth) + leaf + String(repeating: "}\n", count: depth)
}

/// The number of levels below the tree, through the first child.
private func levels(of tree: SafeTree) -> Int {
  var count = 0
  var node = tree
  while let child = node.children.first {
    count += 1
    node = child
  }
  return count
}

@Suite struct HCLBlockListTests {
  @Test func collection() {
    var list: HCLBlockList<Int> = [1, 2, 3]
    #expect(Array(list) == [1, 2, 3])
    #expect(list.count == 3)
    #expect(list[1] == 2)
    #expect(HCLBlockList<Int>().isEmpty)
    #expect(HCLBlockList([4, 5]) == [4, 5])

    let copy = list
    list[0] = 10
    list.append(4)
    list.removeLast(2)
    #expect(list == [10, 2])
    #expect(copy == [1, 2, 3], "a change copies the storage that another list shares")

    var empty = HCLBlockList<Int>()
    empty.append(1)
    #expect(empty == [1])
    #expect(Set([list, copy, [10, 2]]).count == 2)
    #expect(list.description == "[10, 2]")
  }

  @Test func codable() throws {
    let list: HCLBlockList<String> = ["a", "b"]
    let data = try JSONEncoder().encode(list)
    #expect(String(decoding: data, as: UTF8.self) == #"["a","b"]"#)
    #expect(try JSONDecoder().decode(HCLBlockList<String>.self, from: data) == list)
  }

  /// A list nested 100,000 levels deep releases on a 512 KiB stack.
  @Test func deepReleaseOnASmallStack() async {
    let depth = 100_000
    let released = await onSmallStack(depth) { depth in
      var tree = SafeTree()
      for _ in 0..<depth {
        tree = SafeTree(children: [tree])
      }
      // The thread releases the tree here, as the closure returns.
      return levels(of: tree)
    }
    #expect(released == depth)
  }

  #if !os(WASI)
    /// The same release with arrays overflows the stack. This shows that
    /// the test above runs on a stack that recursion overflows.
    @Test func deepArrayReleaseOverflows() async {
      await #expect(processExitsWith: .failure) {
        _ = await onSmallStack(100_000) { depth in
          var tree = ArrayTree()
          for _ in 0..<depth {
            tree = ArrayTree(children: [tree])
          }
          return tree.children.count
        }
      }
    }
  #endif

  /// A tree with HCLBlockList children decodes and releases at any depth,
  /// with no default limit.
  @Test func deepDecodeOnASmallStack() async {
    let depth = 100_000
    let body = parse(nested(depth, leaf: "name = \"leaf\"\n"))
    let result = await onSmallStack(body) { body in
      let (tree, diagnostics) = HCLDecoder().decode(SafeTree.self, from: body).pair
      return (diagnostics.count, tree.map(levels))
    }
    #expect(result == (0, depth))
  }

  @Test func defaultLimitForArrayTree() {
    let limit = HCLDecoder.defaultMaximumBlockDepth
    let (atLimit, atLimitDiagnostics) = HCLDecoder().decode(
      ArrayTree.self, from: parse(nested(limit))
    ).pair
    #expect(atLimit != nil)
    #expect(atLimitDiagnostics.isEmpty, "\(atLimitDiagnostics)")

    let (tooDeep, diagnostics) = HCLDecoder().decode(ArrayTree.self, from: parse(nested(limit + 1)))
      .pair
    #expect(tooDeep == nil)
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Block nested too deeply")
    #expect(diagnostics.first?.detail == "This block is nested more than \(limit) levels deep.")

    let (unlimited, unlimitedDiagnostics) = HCLDecoder(maximumBlockDepth: .max).decode(
      ArrayTree.self, from: parse(nested(limit + 1))
    ).pair
    #expect(unlimited != nil)
    #expect(unlimitedDiagnostics.isEmpty, "\(unlimitedDiagnostics)")
  }

  /// A value at the default limit decodes and releases on a 512 KiB
  /// stack.
  @Test func defaultLimitOnASmallStack() async {
    let body = parse(nested(HCLDecoder.defaultMaximumBlockDepth))
    let decoded = await onSmallStack(body) { body in
      HCLDecoder().decode(ArrayTree.self, from: body).value != nil
    }
    #expect(decoded)
  }

  @Test func explicitLimitForSafeTree() {
    let (tree, diagnostics) = HCLDecoder(maximumBlockDepth: 2).decode(
      SafeTree.self, from: parse(nested(3))
    ).pair
    #expect(tree == nil)
    #expect(diagnostics.first?.detail == "This block is nested more than 2 levels deep.")
  }

  @Test func containsItselfRecursively() {
    #expect(HCLTyped.containsItselfRecursively(ArrayTree.self))
    #expect(HCLTyped.containsItselfRecursively(ReachesArrayTree.self))
    #expect(HCLTyped.containsItselfRecursively(ThroughBody.self))
    #expect(!HCLTyped.containsItselfRecursively(SafeTree.self))
    #expect(!HCLTyped.containsItselfRecursively(MixedA.self))
    #expect(!HCLTyped.containsItselfRecursively(MixedB.self))
    #expect(!HCLTyped.containsItselfRecursively(Flat.self))
  }

}
