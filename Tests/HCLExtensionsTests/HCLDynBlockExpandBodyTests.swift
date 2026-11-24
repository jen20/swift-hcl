import Cty
import HCL
import HCLExtensions
import HCLTest
import Synchronization
import Testing

/// The details that the check of a `for_each` value gives.
private struct ForEachExtra: HCLDiagnosticExtra {}

// MARK: - Helpers for the mock bodies of the tests

private func mockBody(
  _ attributes: [String: any HCLExpression] = [:], _ blocks: [HCLBlock] = []
) -> any HCLBody {
  HCLMockBody(
    HCLBodyContent(attributes: [String: HCLAttribute](mocking: attributes), blocks: blocks))
}

/// A block with one empty label range for each label.
private func block(_ type: String, _ labels: [String] = [], _ body: any HCLBody) -> HCLBlock {
  HCLBlock(
    type: type, labels: labels, body: body,
    labelRanges: Array(repeating: HCLRange.unknown, count: labels.count))
}

private func literal(_ value: CtyValue) -> any HCLExpression {
  HCLMockLiteralExpression(value)
}

private func traversal(_ source: String) -> any HCLExpression {
  HCLMockTraversalExpression(source: source)
}

private func strings(_ values: String...) throws -> CtyValue {
  try .list(values.map { .string($0) })
}

// MARK: - TestExpand

private let expandSource = try! mockBody(
  [:],
  [
    block("a", ["static0"], mockBody(["val": literal(.string("static a 0"))])),
    block(
      "b", [],
      mockBody(
        [:],
        [
          block("c", [], mockBody(["val0": literal(.string("static c 0"))])),
          block(
            "dynamic", ["c"],
            mockBody(
              [
                "for_each": literal(strings("dynamic c 0", "dynamic c 1")),
                "iterator": HCLMockVariableExpression("dyn_c"),
              ],
              [block("content", [], mockBody(["val0": traversal("dyn_c.value")]))])),
        ])),
    block(
      "dynamic", ["a"],
      mockBody(
        [
          "for_each": literal(strings("dynamic a 0", "dynamic a 1", "dynamic a 2")),
          "labels": HCLMockListExpression([traversal("a.key")]),
        ],
        [block("content", [], mockBody(["val": traversal("a.value")]))])),
    block(
      "dynamic", ["b"],
      mockBody(
        [
          "for_each": literal(strings("dynamic b 0", "dynamic b 1")),
          "iterator": HCLMockVariableExpression("dyn_b"),
        ],
        [
          block(
            "content", [],
            mockBody(
              [:],
              [
                block(
                  "c", [],
                  mockBody([
                    "val0": literal(.string("static c 1")),
                    "val1": traversal("dyn_b.value"),
                  ])),
                block(
                  "dynamic", ["c"],
                  mockBody(
                    ["for_each": literal(strings("dynamic c 2", "dynamic c 3"))],
                    [
                      block(
                        "content", [],
                        mockBody([
                          "val0": traversal("c.value"),
                          "val1": traversal("dyn_b.value"),
                        ]))
                    ])),
              ]))
        ])),
    block(
      "dynamic", ["b"],
      mockBody(
        [
          "for_each": literal(
            .map(["foo": strings("dynamic c nested 0", "dynamic c nested 1")])),
          "iterator": HCLMockVariableExpression("dyn_b"),
        ],
        [
          block(
            "content", [],
            mockBody(
              [:],
              [
                block(
                  "dynamic", ["c"],
                  mockBody(
                    ["for_each": traversal("dyn_b.value")],
                    [
                      block(
                        "content", [],
                        mockBody([
                          "val0": traversal("c.value"),
                          "val1": traversal("dyn_b.key"),
                        ]))
                    ]))
              ]))
        ])),
    block("a", ["static1"], mockBody(["val": literal(.string("static a 1"))])),
  ])

private let cValueSpec: HCLSpec = [
  "val0": .attribute("val0", as: .string),
  "val1": .attribute("val1", as: .string),
]

private func cObject(_ val0: String, _ val1: String?) -> CtyValue {
  .object(["val0": .string(val0), "val1": val1.map { .string($0) } ?? .null(.string)])
}

@Test("TestExpand")
func expand() throws {
  let dynamicBody = expandSource.expandingDynamicBlocks()

  // PartialDecode
  let partialSpec = HCLSpec.blockMap(
    "a", labels: ["key"], content: .attribute("val", as: .string, isRequired: true))
  let (partial, diagnostics) = partialSpec.decodePartially(dynamicBody).pair
  let got = partial.content
  let remain = partial.remainder
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  #expect(
    try got
      == .map([
        "static0": .string("static a 0"),
        "static1": .string("static a 1"),
        "0": .string("dynamic a 0"),
        "1": .string("dynamic a 1"),
        "2": .string("dynamic a 2"),
      ]), "got: \(got.debugDescription)")

  // Decode
  let decodeSpec = HCLSpec.blockList("b", content: .blockList("c", content: cValueSpec))
  let (decoded, decodeDiagnostics) = decodeSpec.decode(remain).pair
  #expect(decodeDiagnostics.isEmpty, "\(decodeDiagnostics)")
  let want: CtyValue = try .list([
    .list([
      cObject("static c 0", nil),
      cObject("dynamic c 0", nil),
      cObject("dynamic c 1", nil),
    ]),
    .list([
      cObject("static c 1", "dynamic b 0"),
      cObject("dynamic c 2", "dynamic b 0"),
      cObject("dynamic c 3", "dynamic b 0"),
    ]),
    .list([
      cObject("static c 1", "dynamic b 1"),
      cObject("dynamic c 2", "dynamic b 1"),
      cObject("dynamic c 3", "dynamic b 1"),
    ]),
    .list([
      cObject("dynamic c nested 0", "foo"),
      cObject("dynamic c nested 1", "foo"),
    ]),
  ])
  #expect(decoded == want, "got: \(decoded.debugDescription)")
}

// MARK: - TestExpandWithForEachCheck

/// What the check hook of TestExpandWithForEachCheck saw.
private struct CheckRecord {
  var called = false
  var value: CtyValue?
  var context: HCLEvaluationContext?
}

@Test("TestExpandWithForEachCheck")
func expandWithForEachCheck() throws {
  let forEachExpression = literal(CtyValue.emptyMap(of: .string).marked("boop"))
  // A context is a value, so the test marks it with a variable to know
  // it again.
  let evaluationContext = HCLEvaluationContext(variables: [
    "marker": .string("the context of expand")
  ])
  let source = mockBody(
    [:],
    [
      block(
        "dynamic", ["foo"],
        mockBody(
          ["for_each": forEachExpression], [block("content", [], mockBody())]))
    ])

  let record = Mutex(CheckRecord())
  let expanded = source.expandingDynamicBlocks(
    in: evaluationContext,
    checkingForEach: { value, expression, context in
      record.withLock { $0 = CheckRecord(called: true, value: value, context: context) }
      return [
        HCLDiagnostic(
          severity: .error, summary: "Bad for_each", detail: "I don't like it.",
          expression: expression, evaluationContext: context, extra: ForEachExtra())
      ]
    })

  let (_, diagnostics) = expanded.content(
    matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")])
  ).pair
  #expect(diagnostics.hasErrors)
  try #require(diagnostics.count == 1, "\(diagnostics)")
  #expect(diagnostics[0].summary == "Bad for_each")
  // The extra value lets the application that gave the hook treat its
  // diagnostics in its own way.
  #expect(diagnostics[0].extra(as: ForEachExtra.self) != nil)

  let seen = record.withLock { $0 }
  #expect(seen.called)
  #expect(seen.value?.hasMark("boop") == true)
  #expect(seen.context?.variables == evaluationContext.variables)
}

// MARK: - TestExpandUnknownBodies

private func unknownDynamicBlock(
  _ type: String, labels: (any HCLExpression)? = nil,
  extra: [String: any HCLExpression] = [:]
) -> HCLBlock {
  var attributes: [String: any HCLExpression] = [
    "for_each": literal(.unknown(.map(.string)))
  ]
  attributes["labels"] = labels
  return block(
    "dynamic", [type],
    mockBody(
      attributes,
      [
        block(
          "content", [],
          mockBody(["val": traversal("each.value")].merging(extra) { a, _ in a }))
      ]))
}

private let unknownBodiesSource = mockBody(
  [:],
  [
    unknownDynamicBlock("list"),
    unknownDynamicBlock("tuple"),
    unknownDynamicBlock("set"),
    unknownDynamicBlock(
      "map", labels: HCLMockListExpression([literal(.string("static"))])),
    unknownDynamicBlock(
      "object", labels: HCLMockListExpression([literal(.string("static"))])),
    // Unexpected attributes still give an error.
    unknownDynamicBlock("invalid_list", extra: ["invalid": literal(.string("static"))]),
  ]
).expandingDynamicBlocks()

private let valObjectSpec: HCLSpec = [
  "val": .attribute("val", as: .string)
]

private let valObjectType = CtyType.object(["val": .string])

@Test(
  "TestExpandUnknownBodies",
  arguments: [
    (
      "DecodeList", .blockList("list", content: valObjectSpec),
      .unknown(.list(valObjectType))
    ),
    (
      "DecodeTuple", .blockTuple("tuple", content: valObjectSpec),
      CtyValue.dynamic
    ),
    (
      "DecodeSet", .blockSet("tuple", content: valObjectSpec),
      .unknown(.set(valObjectType))
    ),
    (
      "DecodeMap",
      .blockMap("map", labels: ["key"], content: valObjectSpec),
      .unknown(.map(valObjectType))
    ),
  ] as [(String, HCLSpec, CtyValue)])
func expandUnknownBodies(_ name: String, _ spec: HCLSpec, _ want: CtyValue) {
  let (decoded, diagnostics) = spec.decodePartially(unknownBodiesSource).pair
  let got = decoded.content
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  #expect(got == want, "got: \(got.debugDescription)")
}

@Test("TestExpandUnknownBodies/DecodeInvalidList")
func expandUnknownBodiesInvalidList() {
  let spec = HCLSpec.blockList("invalid_list", content: valObjectSpec)
  let diagnostics = spec.decodePartially(unknownBodiesSource)
    .diagnostics
  #expect(diagnostics.count == 1, "expected 1 extraneous argument")
  #expect(
    diagnostics.description.contains("An argument named \"invalid\" is not expected here."),
    "unexpected diagnostics: \(diagnostics)")
}

// MARK: - TestExpandMarkedForEach

@Test("TestExpandMarkedForEach")
func expandMarkedForEach() throws {
  let source = mockBody(
    [:],
    [
      block(
        "dynamic", ["b"],
        mockBody(
          [
            "for_each": literal(CtyValue.tuple([.string("hey")]).marked("boop")),
            "iterator": traversal("dyn_b"),
          ],
          [
            block(
              "content", [],
              mockBody([
                "val0": literal(.string("static c 1")),
                "val1": traversal("dyn_b.value"),
              ]))
          ]))
    ])
  let spec = HCLSpec.blockList("b", content: cValueSpec)

  let want: CtyValue = try .list([
    CtyValue.object([
      "val0": CtyValue.string("static c 1").marked("boop"),
      "val1": CtyValue.string("hey").marked("boop"),
    ]).marked("boop")
  ])
  let (got, diagnostics) = spec.decode(source.expandingDynamicBlocks()).pair
  #expect(!diagnostics.hasErrors, "\(diagnostics)")
  #expect(got == want, "got: \(got.debugDescription)")
  // The marks must also match.
  #expect(got.unmarkedWithPaths().pathMarks == want.unmarkedWithPaths().pathMarks)
}

// MARK: - TestExpandInvalidIteratorError

@Test("TestExpandInvalidIteratorError")
func expandInvalidIteratorError() throws {
  let source = try mockBody(
    [:],
    [
      block(
        "dynamic", ["b"],
        mockBody(
          [
            "for_each": literal(strings("dynamic b 0", "dynamic b 1")),
            "iterator": literal(.string("dyn_b")),
          ],
          [
            block(
              "content", [],
              mockBody(
                [:],
                [
                  block(
                    "c", [],
                    mockBody([
                      "val0": literal(.string("static c 1")),
                      "val1": traversal("dyn_b.value"),
                    ]))
                ]))
          ]))
    ])
  let spec = HCLSpec.blockList("b", content: .blockList("c", content: cValueSpec))

  let (_, diagnostics) = spec.decode(source.expandingDynamicBlocks()).pair
  #expect(diagnostics.count == 1, "\(diagnostics)")
  #expect(diagnostics.first?.summary == "Invalid expression")
}
