import Cty
import Testing

#if os(WASI)
  // WASM has one thread, and a time limit blocks it until the limit is over.
  private let limit: ConditionTrait = .enabled(if: true)
#else
  private let limit: TimeLimitTrait = .timeLimit(.minutes(1))
#endif

/// Large flat values. The time of each operation must grow with the size of
/// the value, and not with its square. With the square, each test here takes
/// many minutes.
@Suite(limit)
struct LargeValueTests {
  private static let count = 30_000

  @Test func arrayFromJSON() throws {
    let json = "[" + (0..<Self.count).map { "\($0)" }.joined(separator: ",") + "]"
    let value = try CtyValue(json: Array(json.utf8))
    #expect(value.type.length == Self.count)
  }

  @Test func objectFromJSON() throws {
    let json = "{" + (0..<Self.count).map { "\"k\($0)\":\($0)" }.joined(separator: ",") + "}"
    let value = try CtyValue(json: Array(json.utf8))
    #expect(value.dictionaryValue.count == Self.count)
  }

  @Test func typeFromJSON() throws {
    let type = CtyType.tuple(Array(repeating: .string, count: Self.count))
    #expect(try CtyType(json: try type.jsonEncoded()) == type)
  }

  @Test func tupleToList() throws {
    let tuple = CtyValue.tuple((0..<Self.count).map { .number($0) })
    let list = try tuple.converted(to: .list(.string))
    #expect(list.arrayValue.count == Self.count)
  }

  @Test func dictionaryFromMap() throws {
    let map = try CtyValue.map(
      Dictionary(uniqueKeysWithValues: (0..<Self.count).map { ("k\($0)", .number($0)) }))
    #expect(try CtyValueDecoder().decode([String: Int].self, from: map).count == Self.count)
  }
}
