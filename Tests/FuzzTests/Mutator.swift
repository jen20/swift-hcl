// A small mutation fuzzer. It changes the bytes of a seed input at random,
// with a generator that a seed fixes, so each run tries the same inputs and
// a crash happens again on the next run.

import Foundation

/// SplitMix64: a fast generator of pseudo-random numbers with a fixed seed.
struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    state = seed
  }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}

/// Makes inputs from a corpus of seed inputs.
struct Mutator {
  /// The longest input that a mutation makes. Short inputs keep each run
  /// fast.
  static let maximumLength = 4096

  let corpus: [[UInt8]]
  /// Byte strings that mean something to the parser under test. A mutation
  /// can insert one of them.
  let dictionary: [[UInt8]]
  var generator: SeededGenerator

  init(corpus: [[UInt8]], dictionary: [String], seed: UInt64) {
    precondition(!corpus.isEmpty, "the corpus is empty")
    self.corpus = corpus
    self.dictionary = dictionary.map { Array($0.utf8) } + Mutator.invalidUTF8
    generator = SeededGenerator(seed: seed)
  }

  /// Bytes that are not valid UTF-8, or that start a sequence that the
  /// input does not finish.
  private static let invalidUTF8: [[UInt8]] = [
    [0xFF], [0xC4], [0xE2, 0x82], [0xED, 0xA0, 0x80], [0],
  ]

  /// The next input: a seed from the corpus with one to eight changes.
  mutating func next() -> [UInt8] {
    var input = corpus.randomElement(using: &generator)!
    for _ in 0..<Int.random(in: 1...8, using: &generator) {
      mutate(&input)
    }
    if input.count > Mutator.maximumLength {
      input.removeLast(input.count - Mutator.maximumLength)
    }
    return input
  }

  private mutating func mutate(_ input: inout [UInt8]) {
    let position = Int.random(in: 0...input.count, using: &generator)
    switch Int.random(in: 0..<7, using: &generator) {
    case 0 where position < input.count:
      // Change one byte.
      input[position] = UInt8.random(in: 0...255, using: &generator)
    case 3 where !input.isEmpty:
      // Copy a range of the input to another place.
      let start = Int.random(in: 0..<input.count, using: &generator)
      let end = min(input.count, start + Int.random(in: 1...64, using: &generator))
      let insertAt = Int.random(in: 0...input.count, using: &generator)
      input.insert(contentsOf: input[start..<end], at: insertAt)
    case 0, 1, 3:
      // Insert a byte, more often a printable ASCII byte. Cases 0 and 3
      // come here when the input is too short for them.
      let byte =
        Bool.random(using: &generator)
        ? UInt8.random(in: 0x20...0x7E, using: &generator)
        : UInt8.random(in: 0...255, using: &generator)
      input.insert(byte, at: position)
    case 2:
      // Delete a range.
      let end = min(input.count, position + Int.random(in: 1...16, using: &generator))
      input.removeSubrange(position..<end)
    case 4:
      // Insert a range of another seed.
      let other = corpus.randomElement(using: &generator)!
      guard !other.isEmpty else { return }
      let start = Int.random(in: 0..<other.count, using: &generator)
      let end = min(other.count, start + Int.random(in: 1...128, using: &generator))
      input.insert(contentsOf: other[start..<end], at: position)
    case 5:
      // Cut the input short.
      input.removeSubrange(position...)
    default:
      // Insert a word from the dictionary.
      input.insert(contentsOf: dictionary.randomElement(using: &generator)!, at: position)
    }
  }
}

/// The settings of a fuzz run, from environment variables.
///
/// - `SWIFT_HCL_FUZZ_ITERATIONS`: the number of inputs for each target.
///   The default keeps `swift test` fast. Set a larger number for a longer
///   search.
/// - `SWIFT_HCL_FUZZ_SEED`: the seed of the generator. Each seed tries
///   other inputs. The default is fixed, so that each run is the same.
/// - `SWIFT_HCL_FUZZ_TRACE`: a directory. Before each input, the test
///   writes the input to `<target>.input` in this directory. After a
///   crash, that file holds the input that caused it.
enum FuzzSettings {
  static let iterations = environmentInteger("SWIFT_HCL_FUZZ_ITERATIONS") ?? 2000
  static let seed = UInt64(environmentInteger("SWIFT_HCL_FUZZ_SEED") ?? 20_261_209)
  static let traceDirectory = ProcessInfo.processInfo.environment["SWIFT_HCL_FUZZ_TRACE"]

  private static func environmentInteger(_ name: String) -> Int? {
    ProcessInfo.processInfo.environment[name].flatMap { Int($0) }
  }
}

/// Writes each input to the trace file of the target, when the settings
/// ask for a trace.
struct Tracer {
  private let url: URL?

  init(target: String) {
    url = FuzzSettings.traceDirectory.map {
      URL(fileURLWithPath: $0).appendingPathComponent("\(target).input")
    }
  }

  func record(_ input: [UInt8]) {
    guard let url else { return }
    // A trace that cannot be written must not stop the run.
    try? Data(input).write(to: url)
  }
}
