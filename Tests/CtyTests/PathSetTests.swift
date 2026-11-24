import Cty
import Testing

@Suite struct PathSetTests {
  @Test("TestPathSet") func pathSet() {
    let helloWorld: CtyPath = [.attribute("hello"), .attribute("world")]
    var s = CtyPathSet([helloWorld])

    #expect(s.contains(helloWorld), "set does not have hello.world; should have it")
    #expect(
      !s.contains(CtyPath(Array(helloWorld.prefix(1)))), "set has hello; should not have it")
    #expect(Array(s) == [helloWorld], "wrong list result")

    let fooBarBaz: CtyPath = [.attribute("foo"), .index(.string("bar")), .attribute("baz")]
    let fooBar = CtyPath(Array(fooBarBaz.prefix(2)))
    let foo = CtyPath(Array(fooBarBaz.prefix(1)))
    s.insertPrefixes(of: fooBarBaz)
    #expect(s.contains(helloWorld), "set does not have hello.world; should have it")
    #expect(s.contains(fooBarBaz), "set does not have foo['bar'].baz; should have it")
    #expect(s.contains(fooBar), "set does not have foo['bar']; should have it")
    #expect(s.contains(foo), "set does not have foo; should have it")

    s.remove(fooBar)
    #expect(!s.contains(fooBar), "set has foo['bar']; should not have it")
    #expect(s.contains(fooBarBaz), "set does not have foo['bar'].baz; should have it")
    #expect(s.contains(foo), "set does not have foo; should have it")

    var new = CtyPathSet(s)
    #expect(s == new, "new set does not equal original; want equal sets")
    new.remove(helloWorld)
    #expect(s != new, "new set equals original; want non-equal sets")
    new.insert([.attribute("goodbye"), .attribute("world")])
    #expect(s != new, "new set equals original; want non-equal sets")
  }

  // The set operations.
  @Test func setOperations() {
    let a: CtyPath = .attribute("a")
    let b: CtyPath = .attribute("b")
    let c: CtyPath = CtyPath.attribute("a").appendingIndex(0)
    let ab: CtyPathSet = [a, b]
    let bc: CtyPathSet = [b, c]
    #expect(ab.union(bc) == [a, b, c])
    #expect(ab.intersection(bc) == [b])
    #expect(ab.subtracting(bc) == [a])
    #expect(ab.symmetricDifference(bc) == [a, c])
    #expect(CtyPathSet().isEmpty)
    #expect(Array(CtyPathSet()).isEmpty)
    #expect(!ab.isEmpty)
  }

  @Test func unknownKeys() {
    func unknown() -> CtyPath { .index(.unknown(.string)) }
    var s: CtyPathSet = [.index(1), unknown(), unknown()]
    #expect(s.count == 2)
    #expect(s == s)
    #expect(s == [unknown(), .index(1)])
    #expect(s.contains(unknown()))
    #expect(!s.contains(.index(.unknown(.number))))
    s.remove(unknown())
    #expect(s == [.index(1)])
  }

  @Test func equalNumbersAreOneKey() {
    var s: CtyPathSet = [.index(.number(1)), .index(.number(1.0))]
    #expect(s.count == 1)
    #expect(s.contains(.index(.number(1.0))))
    s.remove(.index(.number(1.0)))
    #expect(s.isEmpty)
  }

  @Test func canonicallyEquivalentNamesAreOneName() {
    let precomposed = CtyPath.attribute("\u{e9}")
    let decomposed = CtyPath.attribute("e\u{301}")
    var s: CtyPathSet = [precomposed]
    #expect(s.contains(decomposed))
    s.insert(decomposed)
    #expect(s.count == 1)
    s.remove(decomposed)
    #expect(s.isEmpty)
    #expect(!s.contains(precomposed))
  }

  @Test func orderIsTheOrderOfInsertion() {
    let (a, b, c, d) = (
      CtyPath.attribute("a"), CtyPath.attribute("b"), CtyPath.attribute("c"),
      CtyPath.index(.unknown(.string))
    )
    var s: CtyPathSet = [d, b, a, b]
    #expect(Array(s) == [d, b, a])
    #expect(s == [a, b, d])

    let other: CtyPathSet = [c, a, d]
    #expect(Array(s.union(other)) == [d, b, a, c])
    #expect(Array(other.union(s)) == [c, a, d, b])
    #expect(Array(s.intersection(other)) == [d, a])
    #expect(Array(s.subtracting(other)) == [b])
    #expect(Array(s.symmetricDifference([c, a, .index(0)])) == [d, b, c, .index(0)])

    s.remove(d)
    #expect(Array(s) == [b, a])
    s.insert(d)
    #expect(Array(s) == [b, a, d])
  }

  @Test func iteration() {
    let original: CtyPathSet = [.index(0), .index(1), .index(2)]
    var visited: [CtyPath] = []
    for path in original {
      visited.append(path)
      break
    }
    #expect(visited == [.index(0)])

    var copy = original
    var iterator = copy.makeIterator()
    copy.remove(.index(0))
    copy.insert(.index(3))
    #expect(iterator.next() == .index(0))
    #expect(iterator.next() == .index(1))
    #expect(iterator.next() == .index(2))
    #expect(iterator.next() == nil)
    #expect(Array(original) == [.index(0), .index(1), .index(2)])
    #expect(Array(copy) == [.index(1), .index(2), .index(3)])
  }

  @Test func prefixes() {
    let path = CtyPath.attribute("a").appendingIndex(0)
    #expect(path.hasPrefix([]))
    #expect(CtyPath().hasPrefix([]))
    #expect(path.hasPrefix(.attribute("a")))
    #expect(path.hasPrefix(path))
    #expect(!path.hasPrefix(.attribute("b")))
    #expect(!path.hasPrefix(path.appendingIndex(1)))
    #expect(!CtyPath().hasPrefix(path))
  }
}
