import Cty
import Testing

@Suite struct TypeTests {
  // An absent type is nil.
  @Test("TestNilTypeEquals")
  func nilTypeEquals() {
    let type: CtyType? = nil
    #expect(type == nil)
  }

  // The friendly names.
  @Test(arguments: [
    (CtyType.string, "string", "string"),
    (.number, "number", "number"),
    (.bool, "bool", "bool"),
    (.dynamic, "dynamic", "any type"),
  ])
  func friendlyNames(type: CtyType, name: String, constraintName: String) {
    #expect(type.friendlyName == name)
    #expect(type.friendlyNameForConstraint == constraintName)
  }

  @Test func equality() {
    #expect(CtyType.string == .string)
    #expect(CtyType.string != .number)
    #expect(CtyType.bool != .dynamic)
    #expect(CtyType.dynamic == .dynamic)
  }
}
