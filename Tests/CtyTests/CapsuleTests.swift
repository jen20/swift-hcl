import Cty
import Testing

/// A boxed int, so that a capsule value has an identity.
private final class IntBox: Sendable {
  let value: Int

  init(_ value: Int) {
    self.value = value
  }
}

@Suite struct CapsuleTests {
  @Test("TestCapsuleWithOps")
  func capsuleWithOps() {
    let i = IntBox(0)
    let i2 = IntBox(0)
    let i3 = IntBox(1)
    do {
      let ty = CtyType.capsule(
        "with ops", IntBox.self,
        operations: CtyCapsuleOperations(
          describe: { "test.WithOpsVal(\(($0 as! IntBox).value))" },
          equals: { a, b in .bool((a as! IntBox).value == (b as! IntBox).value) },
          rawEquals: { a, b in (a as! IntBox).value == (b as! IntBox).value }
        ))
      let v = CtyValue.capsule(ty, i)
      let v2 = CtyValue.capsule(ty, i2)
      let v3 = CtyValue.capsule(ty, i3)

      #expect(v.description == "test.WithOpsVal(0)")
      #expect(ty.description == "with ops")
      #expect(v.isEqual(to: v2) == .true)
      #expect(v.isEqual(to: v3) == .false)
      #expect(v == v2)
      #expect(v != v3)
    }
    do {
      let ty = CtyType.capsule("without ops", IntBox.self)
      let v = CtyValue.capsule(ty, i)
      let v2 = CtyValue.capsule(ty, i2)

      #expect(ty.description == "without ops")
      #expect(v.description.hasPrefix("without ops("))
      #expect(v.isEqual(to: v2) == .false)
      #expect(v != v2)
      #expect(v == .capsule(ty, i))
    }
  }

  @Test("TestCapsuleExtensionData")
  func capsuleExtensionData() {
    let ty = CtyType.capsule(
      "with extension data", Int.self,
      operations: CtyCapsuleOperations(extensionData: { key in
        // A plain string is a bad key, used here to keep the test short.
        // Real keys should be of types that the application owns.
        switch key as? String {
        case "hello": "world"
        default: nil
        }
      }))

    #expect(ty.capsuleExtensionData("hello") as? String == "world")
    #expect(ty.capsuleExtensionData("nonexistent") == nil)

    let ty2 = CtyType.capsule("without extension data", Int.self)
    #expect(ty2.capsuleExtensionData("hello") == nil)
  }

  // The accessors of capsule types and values.
  @Test func capsuleAccessors() {
    let ty = CtyType.capsule("thing", IntBox.self)
    let other = CtyType.capsule("thing", IntBox.self)
    #expect(ty.isCapsuleType)
    #expect(ty == ty)
    #expect(ty != other)
    #expect(ty.friendlyName == "thing")
    #expect(ObjectIdentifier(ty.encapsulatedType) == ObjectIdentifier(IntBox.self))
    #expect(!ty.hasDynamicTypes)
    let box = IntBox(5)
    let value = CtyValue.capsule(ty, box)
    #expect(value.type == ty)
    #expect(value.encapsulatedValue as? IntBox === box)
    // Without an identity, a value is equal only to itself.
    let structType = CtyType.capsule("int", Int.self)
    let five = CtyValue.capsule(structType, 5)
    #expect(five == five)
    #expect(five != .capsule(structType, 5))
  }
}
