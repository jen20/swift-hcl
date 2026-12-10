// Fuzz tests of the parsers and decoders that read untrusted input. Each
// target reads inputs from `Mutator` on a thread with a 512 KiB stack. A
// test fails if a target traps, recurses too deep for that stack, or breaks
// a property that the target checks. See `FuzzSettings` for a longer run.

import Cty
import CtyMessagePack
import CtyStdlib
import Foundation
import HCL
import HCLWrite
import TestSupport
import Testing

/// One part of the package that the fuzzer calls.
struct FuzzTarget: Sendable, CustomTestStringConvertible {
  let name: String
  let corpus: @Sendable () -> [[UInt8]]
  let dictionary: [String]
  /// Runs one input. It gives a description of a broken property, or `nil`.
  let run: @Sendable ([UInt8]) -> String?

  var testDescription: String { name }
}

@Test("Fuzz", arguments: fuzzTargets)
func fuzz(_ target: FuzzTarget) async {
  let failures = await onSmallStack(target) { target in
    var mutator = Mutator(
      corpus: target.corpus(), dictionary: target.dictionary,
      seed: FuzzSettings.seed ^ UInt64(truncatingIfNeeded: target.name.hashValueStable))
    let tracer = Tracer(target: target.name)
    var failures: [String] = []
    for _ in 0..<FuzzSettings.iterations {
      let input = mutator.next()
      tracer.record(input)
      if let failure = target.run(input) {
        failures.append(
          "\(failure)\ninput: \(String(decoding: input, as: UTF8.self).debugDescription)")
      }
      if failures.count >= 5 { break }
    }
    return failures
  }
  for failure in failures {
    Issue.record(Comment(rawValue: failure))
  }
}

let fuzzTargets: [FuzzTarget] = [
  FuzzTarget(
    name: "native-configuration", corpus: { Corpus.native }, dictionary: Corpus.nativeWords,
    run: { input in
      let (file, _) = HCLSyntax.parseConfiguration(input, filename: "fuzz.hcl").pair
      evaluateAttributes(of: file.body)
      return nil
    }),
  FuzzTarget(
    name: "native-expression", corpus: { Corpus.expressions }, dictionary: Corpus.nativeWords,
    run: { input in
      let (expression, _) = HCLSyntax.parseExpression(input, filename: "fuzz.hcl").pair
      _ = expression.evaluate(in: fuzzContext)
      _ = HCLSyntax.parseAbsoluteTraversal(input, filename: "fuzz.hcl")
      _ = HCLSyntax.parseAbsoluteTraversalPattern(input, filename: "fuzz.hcl")
      return nil
    }),
  FuzzTarget(
    name: "native-template", corpus: { Corpus.templates }, dictionary: Corpus.nativeWords,
    run: { input in
      let (expression, _) = HCLSyntax.parseTemplate(input, filename: "fuzz.hcl").pair
      _ = expression.evaluate(in: fuzzContext)
      return nil
    }),
  FuzzTarget(
    name: "json-configuration", corpus: { Corpus.json }, dictionary: Corpus.jsonWords,
    run: { input in
      let (file, _) = HCLJSON.parseConfiguration(input, filename: "fuzz.json").pair
      evaluateAttributes(of: file.body)
      let (expression, _) = HCLJSON.parseExpression(input, filename: "fuzz.json").pair
      _ = expression.evaluate(in: fuzzContext)
      return nil
    }),
  FuzzTarget(
    name: "hclwrite-parse", corpus: { Corpus.native }, dictionary: Corpus.nativeWords,
    run: { input in
      _ = HCLWrite.parseExpression(input, filename: "fuzz.hcl")
      guard let file = HCLWrite.parseConfiguration(input, filename: "fuzz.hcl").value else {
        return nil
      }
      // The tree keeps every token, so its bytes are the formatted source.
      let fromTree = file.bytes
      let formatted = HCLWrite.format(input)
      guard fromTree == formatted else {
        return """
          the bytes of the parsed file are not the formatted source
          from the tree: \(String(decoding: fromTree, as: UTF8.self).debugDescription)
          formatted:     \(String(decoding: formatted, as: UTF8.self).debugDescription)
          """
      }
      return nil
    }),
  FuzzTarget(
    name: "hclwrite-format", corpus: { Corpus.native }, dictionary: Corpus.nativeWords,
    run: { input in
      _ = HCLWrite.format(input)
      return nil
    }),
  FuzzTarget(
    name: "cty-json", corpus: { Corpus.ctyJSON }, dictionary: Corpus.jsonWords,
    run: { input in
      _ = try? CtyType(json: input)
      if let type = try? CtyType.implied(byJSON: input) {
        _ = try? CtyValue(json: input, as: type)
      }
      for type in Corpus.decodeTypes {
        _ = try? CtyValue(json: input, as: type)
      }
      return nil
    }),
  FuzzTarget(
    name: "cty-msgpack", corpus: { Corpus.msgpack }, dictionary: [],
    run: { input in
      if let type = try? CtyType.implied(byMessagePack: input) {
        _ = try? CtyValue(messagePack: input, as: type)
      }
      for type in Corpus.decodeTypes {
        _ = try? CtyValue(messagePack: input, as: type)
      }
      return nil
    }),
]

/// Evaluates each attribute of a body that has only attributes.
private func evaluateAttributes(of body: any HCLBody) {
  let (attributes, _) = body.attributesOnly().pair
  for attribute in attributes.values {
    _ = attribute.expression.evaluate(in: fuzzContext)
  }
}

/// Variables of many types, and the stdlib functions. The regex functions
/// are left out, because the default engine can take exponential time.
/// `format` and `formatlist` are left out, because they allocate as much
/// memory as the width of a verb asks for, as they do in go-cty.
private let fuzzContext = HCLEvaluationContext(
  variables: [
    "s": .string("text"),
    "n": .number(42),
    "b": .true,
    "l": try! .list([.string("a"), .string("b")]),
    "m": try! .map(["k": .number(1)]),
    "o": .object(["a": .string("x"), "b": .tuple([.number(1), .false])]),
    "u": .unknown(.string),
    "d": .dynamic,
    "z": .null(.string),
    "e": .emptyTuple,
    "secret": CtyValue.string("hidden").marked("sensitive"),
  ],
  functions: [
    "abs": CtyFunction.absolute, "add": CtyFunction.add,
    "ceil": CtyFunction.ceil, "chomp": CtyFunction.chomp, "chunklist": CtyFunction.chunkList,
    "coalesce": CtyFunction.coalesce, "coalescelist": CtyFunction.coalesceList,
    "compact": CtyFunction.compact, "concat": CtyFunction.concat, "contains": CtyFunction.contains,
    "csvdecode": CtyFunction.csvDecode, "distinct": CtyFunction.distinct,
    "element": CtyFunction.element, "flatten": CtyFunction.flatten, "floor": CtyFunction.floor,
    "formatdate": CtyFunction.formatDate,
    "indent": CtyFunction.indent, "index": CtyFunction.index,
    "int": CtyFunction.int, "join": CtyFunction.join, "jsondecode": CtyFunction.jsonDecode,
    "jsonencode": CtyFunction.jsonEncode, "keys": CtyFunction.keys, "length": CtyFunction.length,
    "log": CtyFunction.log, "lookup": CtyFunction.lookup, "lower": CtyFunction.lower,
    "max": CtyFunction.max, "merge": CtyFunction.merge, "min": CtyFunction.min,
    "parseint": CtyFunction.parseInt, "pow": CtyFunction.pow, "range": CtyFunction.range,
    "reverse": CtyFunction.reverse, "reverselist": CtyFunction.reverseList,
    "setintersection": CtyFunction.setIntersection, "setproduct": CtyFunction.setProduct,
    "setsubtract": CtyFunction.setSubtract, "setunion": CtyFunction.setUnion,
    "signum": CtyFunction.signum, "slice": CtyFunction.slice, "sort": CtyFunction.sort,
    "split": CtyFunction.split, "strlen": CtyFunction.stringLength, "substr": CtyFunction.substring,
    "timeadd": CtyFunction.timeAdd, "title": CtyFunction.title, "trim": CtyFunction.trim,
    "trimprefix": CtyFunction.trimPrefix, "trimspace": CtyFunction.trimSpace,
    "trimsuffix": CtyFunction.trimSuffix, "upper": CtyFunction.upper, "values": CtyFunction.values,
    "zipmap": CtyFunction.zipMap,
  ])

extension String {
  /// A hash that is the same in each run, unlike `hashValue`.
  fileprivate var hashValueStable: Int {
    var hash: UInt64 = 0xCBF2_9CE4_8422_2325
    for byte in utf8 {
      hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3
    }
    return Int(truncatingIfNeeded: hash)
  }
}
