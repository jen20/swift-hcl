import Cty
import Testing

@Suite struct ValueLiteralsTests {
  @Test func literals() throws {
    let name = "web"
    let value: CtyValue = [
      "name": "\(name)-1",
      "port": 8080,
      "ratio": 0.5,
      "enabled": true,
      "limits": ["cpu": 2],
    ]
    #expect(
      value
        == .object([
          "name": .string("web-1"),
          "port": .number(8080),
          "ratio": .number(0.5),
          "enabled": .true,
          "limits": .object(["cpu": .number(2)]),
        ]))
    let empty: CtyValue = [:]
    #expect(empty == .emptyObject)
  }

  @Test func integersOfAnySize() throws {
    #expect(CtyValue.number(Int8.min) == .number(-128))
    #expect(try CtyValue.number(UInt64.max) == .number(parsing: "18446744073709551615"))
    #expect(try CtyValue.number(UInt128.max) == .number(parsing: String(UInt128.max)))
    #expect(try CtyValue.number(Int128.min) == .number(parsing: String(Int128.min)))
  }

  @Test func elementsAreACollection() throws {
    let map = try CtyValue.map(["b": 2, "a": 1])
    #expect(map.elements.count == 2)
    #expect(map.elements.first?.key == "a")
    #expect(map.elements[1].value == 2)
    #expect(map.elements.reversed().map(\.key) == ["b", "a"])
    #expect(CtyValue.emptyList(of: .string).elements.isEmpty)
  }

  @Test func valueSetsCompare() throws {
    let a = CtyValueSet(elementType: .string, values: ["x", "y"])
    let b = CtyValueSet(elementType: .string, values: ["y", "x"])
    #expect(a == b)
    #expect(a != CtyValueSet(elementType: .string, values: ["x"]))
    #expect(CtyValueSet(elementType: .string) != CtyValueSet(elementType: .number))
    #expect(CtyValueSet(elementType: .string).isEmpty)
  }

  @Test func typedCapsules() throws {
    let points = CtyCapsule<Point>(
      "point",
      operations: .init(
        areEqual: { $0 == $1 },
        hashKey: { "\($0.x),\($0.y)" },
        conversionFrom: { type in
          guard type == .string else { return nil }
          return { point, _ in .string("\(point.x),\(point.y)") }
        },
        conversionTo: { type in
          guard type == .number else { return nil }
          return { value, _ in Point(x: value.intValue ?? 0, y: 0) }
        }))
    let value = points(Point(x: 1, y: 2))
    #expect(value.type == points.type)
    #expect(points.wrappedValue(of: value) == Point(x: 1, y: 2))
    #expect(value == points(Point(x: 1, y: 2)))
    #expect(try CtyValue.set([value, points(Point(x: 1, y: 2))]).elements.count == 1)
    #expect(try value.converted(to: .string) == "1,2")
    #expect(try CtyValue.number(7).converted(to: points.type) == points(Point(x: 7, y: 0)))
    #expect(CtyCapsule<Point>("point").type != points.type)
  }

  @Test func transformReplacesAValueBeforeItGoesIntoIt() throws {
    let value: CtyValue = ["secret": ["key": "k"], "name": "n"]
    let got = try value.transformed(
      entering: { path, value in path == .attribute("secret") ? "hidden" : value },
      exiting: { _, value in value })
    #expect(got == ["secret": "hidden", "name": "n"])
  }
}

private struct Point: Equatable {
  var x: Int
  var y: Int
}
