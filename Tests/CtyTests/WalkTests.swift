import Cty
import TestSupport
import Testing

/// A call of a walk: the `%#v` text of the path and the friendly name of
/// the type.
private struct Call: Hashable, CustomStringConvertible {
  let path: String
  let type: String

  init(_ path: String, _ type: String) {
    self.path = path
    self.type = type
  }

  var description: String { "{\(path), \(type)}" }
}

private func pathsOfPrimitives(_ path: CtyPath, _ value: CtyValue) -> CtyValue {
  value.type.isPrimitiveType ? .string(goText(path)) : value
}

private func onlyPrimitives(_ path: CtyPath, _ value: CtyValue) throws -> CtyValue {
  if value.type.isPrimitiveType { return value }
  throw CtyPathError(
    path: path, message: "expected primitive type, was \(goText(value.type))")
}

/// A value nested 100,000 levels deep, in lists and objects in turn, with
/// a string at the bottom.
private func deeplyNested() throws -> (value: CtyValue, path: CtyPath) {
  var value = CtyValue.string("deep")
  var steps: [CtyPathStep] = []
  for i in 0..<100_000 {
    value = try i % 2 == 0 ? .list([value]) : .object(["a": value])
    steps.append(i % 2 == 0 ? .index(.number(0)) : .attribute("a"))
  }
  return (value, CtyPath(steps.reversed()))
}

@Suite struct WalkTests {
  @Test("TestWalk") func walk() throws {
    let value = try CtyValue.object([
      "string": .string("hello"),
      "number": .number(10),
      "bool": .true,
      "list": .list([.true]),
      "list_empty": .emptyList(of: .bool),
      "set": .set([.true]),
      "set_empty": .emptyList(of: .bool),
      "tuple": .tuple([.true]),
      "tuple_empty": .emptyTuple,
      "map": .map(["true": .true]),
      "map_empty": .emptyMap(of: .bool),
      "object": .object(["true": .true]),
      "object_empty": .emptyObject,
      "null": .null(.list(.string)),
      "unknown": .unknown(.map(.bool)),
      "marked_string": CtyValue.string("boop").marked("blorp"),
      "marked_list": CtyValue.list([.true]).marked("blorp"),
      "marked_tuple": CtyValue.tuple([.true]).marked("blorp"),
      "marked_set": CtyValue.set([.true]).marked("blorp"),
      "marked_object": CtyValue.object(["true": .true]).marked("blorp"),
      "marked_map": .map(["true": .true]),
    ])

    let wantCalls: Set<Call> = [
      Call(#"cty.Path(nil)"#, "object"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"string"}}"#, "string"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"number"}}"#, "number"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"bool"}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"list"}}"#, "list of bool"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"list"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"list_empty"}}"#, "list of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"set"}}"#, "set of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"set"}, cty.IndexStep{Key:cty.True}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"set_empty"}}"#, "list of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"tuple"}}"#, "tuple"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"tuple"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"tuple_empty"}}"#, "tuple"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"map"}, cty.IndexStep{Key:cty.StringVal("true")}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"map"}}"#, "map of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"map_empty"}}"#, "map of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"object"}}"#, "object"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"object"}, cty.GetAttrStep{Name:"true"}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"object_empty"}}"#, "object"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"null"}}"#, "list of string"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"unknown"}}"#, "map of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_string"}}"#, "string"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_list"}}"#, "list of bool"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"marked_list"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#,
        "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_set"}}"#, "set of bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_set"}, cty.IndexStep{Key:cty.True}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_object"}}"#, "object"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"marked_object"}, cty.GetAttrStep{Name:"true"}}"#, "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_tuple"}}"#, "tuple"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"marked_tuple"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#,
        "bool"),
      Call(#"cty.Path{cty.GetAttrStep{Name:"marked_map"}}"#, "map of bool"),
      Call(
        #"cty.Path{cty.GetAttrStep{Name:"marked_map"}, cty.IndexStep{Key:cty.StringVal("true")}}"#,
        "bool"),
    ]

    var gotCallsWalk: Set<Call> = []
    value.walk { path, value in
      gotCallsWalk.insert(Call(goText(path), value.type.friendlyName))
      return .visitChildren
    }
    var gotCallsDeepValues: Set<Call> = []
    for (path, value) in value.deepValues {
      gotCallsDeepValues.insert(Call(goText(path), value.type.friendlyName))
    }
    #expect(gotCallsWalk == wantCalls)
    #expect(gotCallsDeepValues == wantCalls)
  }

  @Test("TestTransformWithTransformer") func transformWithTransformer() throws {
    let value = try CtyValue.object([
      "string": .string("hello"),
      "number": .number(10),
      "bool": .true,
      "list": .list([.true]),
      "list_empty": .emptyList(of: .bool),
      "set": .set([.true]),
      "set_empty": .emptyList(of: .bool),
      "tuple": .tuple([.true]),
      "tuple_empty": .emptyTuple,
      "map": .map(["true": .true]),
      "map_empty": .emptyMap(of: .bool),
      "object": .object(["true": .true]),
      "object_empty": .emptyObject,
      "null": .null(.string),
      "unknown": .unknown(.bool),
      "null_list": .null(.list(.string)),
      "unknown_map": .unknown(.map(.bool)),
      "marked_string": CtyValue.string("hello").marked("blorp"),
      "marked_list": CtyValue.list([.true]).marked("blorp"),
      "marked_set": CtyValue.set([.true]).marked("blorp"),
      "marked_tuple": CtyValue.tuple([.true]).marked("blorp"),
      "marked_map": CtyValue.map(["true": .true]).marked("blorp"),
      "marked_object": CtyValue.object(["true": .true]).marked("blorp"),
    ])

    let wantValue = try CtyValue.object([
      "string": .string(#"cty.Path{cty.GetAttrStep{Name:"string"}}"#),
      "number": .string(#"cty.Path{cty.GetAttrStep{Name:"number"}}"#),
      "bool": .string(#"cty.Path{cty.GetAttrStep{Name:"bool"}}"#),
      "list": .list([
        .string(#"cty.Path{cty.GetAttrStep{Name:"list"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#)
      ]),
      "list_empty": .emptyList(of: .bool),
      "set": .set([.string(#"cty.Path{cty.GetAttrStep{Name:"set"}, cty.IndexStep{Key:cty.True}}"#)]
      ),
      "set_empty": .emptyList(of: .bool),
      "tuple": .tuple([
        .string(#"cty.Path{cty.GetAttrStep{Name:"tuple"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#)
      ]),
      "tuple_empty": .emptyTuple,
      "map": .map([
        "true": .string(
          #"cty.Path{cty.GetAttrStep{Name:"map"}, cty.IndexStep{Key:cty.StringVal("true")}}"#)
      ]),
      "map_empty": .emptyMap(of: .bool),
      "object": .object([
        "true": .string(#"cty.Path{cty.GetAttrStep{Name:"object"}, cty.GetAttrStep{Name:"true"}}"#)
      ]),
      "object_empty": .emptyObject,
      "null": .string(#"cty.Path{cty.GetAttrStep{Name:"null"}}"#),
      "unknown": .string(#"cty.Path{cty.GetAttrStep{Name:"unknown"}}"#),
      "null_list": .null(.list(.string)),
      "unknown_map": .unknown(.map(.bool)),
      "marked_string": .string(#"cty.Path{cty.GetAttrStep{Name:"marked_string"}}"#),
      "marked_list": CtyValue.list([
        .string(
          #"cty.Path{cty.GetAttrStep{Name:"marked_list"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#)
      ]).marked("blorp"),
      "marked_set": CtyValue.set([
        .string(#"cty.Path{cty.GetAttrStep{Name:"marked_set"}, cty.IndexStep{Key:cty.True}}"#)
      ]).marked("blorp"),
      "marked_tuple": CtyValue.tuple([
        .string(
          #"cty.Path{cty.GetAttrStep{Name:"marked_tuple"}, cty.IndexStep{Key:cty.NumberIntVal(0)}}"#
        )
      ]).marked("blorp"),
      "marked_map": CtyValue.map([
        "true": .string(
          #"cty.Path{cty.GetAttrStep{Name:"marked_map"}, cty.IndexStep{Key:cty.StringVal("true")}}"#
        )
      ]).marked("blorp"),
      "marked_object": CtyValue.object([
        "true": .string(
          #"cty.Path{cty.GetAttrStep{Name:"marked_object"}, cty.GetAttrStep{Name:"true"}}"#)
      ]).marked("blorp"),
    ])

    do {
      let got = try value.transformed(pathsOfPrimitives)
      #expect(got == wantValue, "wrong result\ngot:  \(got)\nwant: \(wantValue)")
    } catch {
      Issue.record("unexpected error: \(error)")
    }
  }

  @Test("TestTransformWithTransformer_error") func transformWithTransformerError() throws {
    let value = try CtyValue.object([
      "string": .string("hello"),
      "number": .number(10),
      "bool": .true,
      "list": .list([.true]),
    ])
    // The transform throws, so there is no result.
    do {
      _ = try value.transformed(onlyPrimitives)
      Issue.record("expected error, got nil")
    } catch let error as CtyPathError {
      #expect(error.path == .attribute("list"))
      #expect(error.message == "expected primitive type, was cty.List(cty.Bool)")
    } catch {
      Issue.record("expected PathError, got \(error)")
    }
  }

  @Test("TestTransform") func transform() throws {
    let value = try CtyValue.object([
      "list": .list([.true, .true, .false]),
      "set": .set([.true, .false]),
      "map": .map(["a": .true, "b": .false]),
      "object": .object(["a": .true, "b": .list([.false, .false, .false])]),
    ])
    let wantValue = try CtyValue.object([
      "list": .list([.false, .false, .true]),
      "set": .set([.true, .false]),
      "map": .map(["a": .false, "b": .true]),
      "object": .object(["a": .false, "b": .list([.true, .true, .true])]),
    ])
    let got = try value.transformed { _, value in value.type == .bool ? value.not() : value }
    #expect(got == wantValue, "wrong value\n got: \(got)\nwant: \(wantValue)")
  }

  // A transform that gives the elements of a list different types
  // cannot rebuild the list, so it throws at the path of the list.
  @Test func transformThatBreaksAnElementTypeThrows() throws {
    let value = try CtyValue.object(["list": .list([.true, .false])])
    do {
      _ = try value.transformed { path, value in
        path == CtyPath.attribute("list").appendingIndex(0) ? .number(1) : value
      }
      Issue.record("expected error, got a value")
    } catch let error as CtyPathError {
      #expect(error.path == .attribute("list"))
      #expect(error.message == "inconsistent list element types (number then bool)")
    }
  }

  @Test("TestTransformMarked") func transformMarked() throws {
    let value = try CtyValue.object([
      "list": CtyValue.list([.true, .true, .false]).marked("mark"),
      "set": CtyValue.set([.true, .false]).marked("mark"),
      "map": CtyValue.map(["a": .true, "b": .false]).marked("mark"),
      "object": CtyValue.object(["a": .true, "b": .list([.false, .false, .false])]).marked("mark"),
    ])
    // This transform does nothing, so values and marks stay the same.
    let got = try value.transformed { _, value in value }
    #expect(got == value, "wrong value\n got: \(got)\nwant: \(value)")
  }

  // A walk that does not go into a value, and a walk that
  // stops with an error.
  @Test func walkSkipsAndStops() throws {
    let value = try CtyValue.object(["a": .list([.true]), "b": .list([.false])])
    var paths: [CtyPath] = []
    value.walk { path, _ in
      paths.append(path)
      return path == .attribute("a") ? .skipChildren : .visitChildren
    }
    #expect(
      paths == [[], .attribute("a"), .attribute("b"), CtyPath.attribute("b").appendingIndex(0)])

    var seen = 0
    #expect(throws: CtyError("stop")) {
      try value.walk { _, _ throws(CtyError) in
        seen += 1
        if seen == 2 { throw CtyError("stop") }
        return .visitChildren
      }
    }
    #expect(seen == 2)

    // The loop of deepValues can stop early too.
    #expect(value.deepValues.prefix(2).map(\.path) == [[], .attribute("a")])
  }

  // The walks work on values nested deeper than a recursive
  // walk can handle.
  @Test func walksOfDeeplyNestedValues() throws {
    let (value, path) = try deeplyNested()

    var count = 0
    var deepest = CtyPath()
    value.walk { path, value in
      count += 1
      if value.type == .string { deepest = path }
      return .visitChildren
    }
    #expect(count == 100_001)
    #expect(deepest == path)

    var last: (path: CtyPath, value: CtyValue)?
    // Keep only the last path: a path that the loop keeps makes the
    // iterator copy its path at the next step.
    for item in value.deepValues where item.value.type == .string { last = item }
    #expect(last?.path == path)
    #expect(last?.value == .string("deep"))

    #expect(try path.apply(to: value) == .string("deep"))

    let transformed = try value.transformed { path, value in
      value.type == .string ? .string("\(path.count)") : value
    }
    #expect(try path.apply(to: transformed) == .string("100000"))

    let same = try value.transformed(pathsOfPrimitives).transformed { _, value in value }
    #expect(try path.apply(to: same) == .string(goText(path)))
  }
}
