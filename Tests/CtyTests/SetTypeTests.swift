import Cty
import Testing

private final class CapsuleTypeForSetTests: Sendable {
  let name: String

  init(_ name: String) {
    self.name = name
  }
}

@Suite struct SetTypeTests {
  // The mechanisms that let an application implement set operations with
  // the underlying set, as the set functions of the stdlib do.
  @Test("TestSetOperations")
  func setOperations() throws {
    let s1 = try CtyValue.set([.string("a"), .string("b"), .string("c")])
    let s2 = try CtyValue.set([.string("c"), .string("d"), .string("e")])

    let s3 = CtyValue.set(s1.setValue.union(s2.setValue))

    #expect(s3.elementCount == 5)
    for want in ["a", "b", "c", "d", "e"] {
      #expect(s3.contains(.string(want)) == .true, "missing element \(want)")
    }
  }

  private static func encapsulatedNames(_ values: [CtyValue]) -> [String] {
    values.map { ($0.encapsulatedValue as! CapsuleTypeForSetTests).name }.sorted()
  }

  private static let typeWithHash = CtyType.capsule(
    "with hash function", CapsuleTypeForSetTests.self,
    operations: CtyCapsuleOperations(
      rawEquals: { a, b in
        (a as! CapsuleTypeForSetTests).name == (b as! CapsuleTypeForSetTests).name
      },
      hashKey: { ($0 as! CapsuleTypeForSetTests).name }
    ))
  private static let typeWithoutHash = CtyType.capsule(
    "without hash function", CapsuleTypeForSetTests.self,
    operations: CtyCapsuleOperations(rawEquals: { a, b in
      (a as! CapsuleTypeForSetTests).name == (b as! CapsuleTypeForSetTests).name
    }))
  private static let typeWithoutEquals = CtyType.capsule(
    "without hash function", CapsuleTypeForSetTests.self)

  @Test("TestSetOfCapsuleType")
  func setOfCapsuleType() throws {
    // With a hash function, the set can spread its values over more
    // buckets.
    do {
      let ty = Self.typeWithHash
      let v = try CtyValue.set([
        .capsule(ty, CapsuleTypeForSetTests("a")),
        .capsule(ty, CapsuleTypeForSetTests("b")),
        .capsule(ty, CapsuleTypeForSetTests("a")),
        .capsule(ty, CapsuleTypeForSetTests("c")),
      ])
      #expect(Self.encapsulatedNames(v.arrayValue) == ["a", "b", "c"])
    }
    // Without a hash function, the behavior is the same, but all values
    // are in one bucket.
    do {
      let ty = Self.typeWithoutHash
      let v = try CtyValue.set([
        .capsule(ty, CapsuleTypeForSetTests("a")),
        .capsule(ty, CapsuleTypeForSetTests("b")),
        .capsule(ty, CapsuleTypeForSetTests("a")),
        .capsule(ty, CapsuleTypeForSetTests("c")),
      ])
      #expect(Self.encapsulatedNames(v.arrayValue) == ["a", "b", "c"])
    }
    // Without an equals function, the set compares the identity of the
    // objects, so equal names do not coalesce, but the same object does.
    do {
      let ty = Self.typeWithoutEquals
      let d = CapsuleTypeForSetTests("d")
      let v = try CtyValue.set([
        .capsule(ty, CapsuleTypeForSetTests("a")),
        .capsule(ty, CapsuleTypeForSetTests("b")),
        .capsule(ty, d),
        .capsule(ty, CapsuleTypeForSetTests("a")),
        .capsule(ty, CapsuleTypeForSetTests("c")),
        .capsule(ty, d),
      ])
      #expect(Self.encapsulatedNames(v.arrayValue) == ["a", "a", "b", "c", "d"])
    }
  }
}
