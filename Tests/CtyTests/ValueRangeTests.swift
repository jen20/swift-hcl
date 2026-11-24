// These tests check the ranges of refined and known values, and that
// refinements take part in raw equality.

import Cty
import Testing

@Suite struct ValueRangeTests {
  @Test func unrefinedUnknownHasAnUnconstrainedRange() {
    let range = CtyValue.unknown(.number).range
    #expect(range.type == .number)
    #expect(range.canBeNull)
    #expect(range.lowerBound == .unbounded)
    #expect(range.upperBound == .unbounded)
  }

  @Test func refinedNumberRange() {
    let value = CtyValue.unknown(.number).refined {
      $0.excludeNull()
      $0.limitNumber(from: .inclusive(.number(1)))
      $0.limitNumber(to: .exclusive(.number(5)))
    }
    let range = value.range
    #expect(!range.canBeNull)
    #expect(range.lowerBound == .inclusive(.number(1)))
    #expect(range.upperBound == .exclusive(.number(5)))
  }

  @Test func aLooserBoundKeepsTheTighterOne() {
    let value = CtyValue.unknown(.number).refined {
      $0.limitNumber(from: .inclusive(.number(3)))
      $0.limitNumber(from: .inclusive(.number(1)))
      $0.limitNumber(to: .inclusive(.number(5)))
      $0.limitNumber(to: .inclusive(.number(8)))
    }
    #expect(value.range.lowerBound == .inclusive(.number(3)))
    #expect(value.range.upperBound == .inclusive(.number(5)))
  }

  @Test func infiniteBoundsAreNotStored() {
    let value = CtyValue.unknown(.number).refined {
      $0.limitNumber(from: .inclusive(.negativeInfinity), to: .inclusive(.positiveInfinity))
    }
    #expect(value == .unknown(.number).refined { _ in })
    #expect(value.range.lowerBound == .unbounded)
  }

  @Test func refiningARefinedValueKeepsItsRefinements() {
    let value = CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "ab") }
    let more = value.refinedAsNotNull()
    #expect(more.range.stringPrefix == "ab")
    #expect(!more.range.canBeNull)
  }

  @Test func refinedStringAndCollectionRanges() {
    let string = CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "foo-") }
    #expect(string.range.stringPrefix == "foo-")
    #expect(string.range.canBeNull)

    let list = CtyValue.unknown(.list(.string)).refined {
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    }
    #expect(list.range.minimumLength == 2)
    #expect(list.range.maximumLength == 4)
    #expect(CtyValue.unknown(.list(.string)).range.maximumLength == nil)
  }

  @Test func refinementsTakePartInRawEquality() {
    #expect(CtyValue.unknown(.string) != .unknown(.string).refinedAsNotNull())
    #expect(CtyValue.unknown(.string).refinedAsNotNull() == .unknown(.string).refinedAsNotNull())
    #expect(
      CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "a") }
        != .unknown(.string).refined { $0.requirePrefix(exactly: "b") })
    #expect(
      CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(1))) }
        != .unknown(.number).refined { $0.limitNumber(from: .exclusive(.number(1))) })
    #expect(
      CtyValue.unknown(.list(.string)).refined { $0.limitLength(to: ...2) }
        != .unknown(.list(.string)).refined { $0.limitLength(to: ...3) })
  }

  @Test func refinementKeepsTheMarks() {
    let value = CtyValue.unknown(.string).marked("sensitive").refinedAsNotNull()
    #expect(value.hasMark("sensitive"))
    #expect(value.unmarked().value == .unknown(.string).refinedAsNotNull())
  }

  @Test func anUnboundedRangeIncludesTheInfinities() {
    let unknownBool = CtyValue.unknown(.bool).refinedAsNotNull()
    let range = CtyValue.unknown(.number).range
    #expect(range.includes(.negativeInfinity) == unknownBool)
    #expect(range.includes(.positiveInfinity) == unknownBool)
  }

  @Test func refinedPassesOnTheErrorOfItsClosure() {
    #expect(throws: CtyError.self) {
      try CtyValue.unknown(.number).refined { _ in throw CtyError("no") }
    }
  }

  @Test func knownValueRanges() throws {
    #expect(CtyValue.string("hello").range.stringPrefix == "hello")
    #expect(!CtyValue.string("hello").range.canBeNull)
    #expect(CtyValue.number(4).range.lowerBound == .inclusive(.number(4)))
    #expect(CtyValue.number(4).range.upperBound == .inclusive(.number(4)))
    let list = try CtyValue.list([.string("a"), .string("b")])
    #expect(list.range.minimumLength == 2)
    #expect(list.range.maximumLength == 2)
    #expect(CtyValue.null(.string).range.canBeNull)
    #expect(!CtyValue.true.range.canBeNull)
  }

  @Test func aSetWithUnknownElementsHasALengthRange() throws {
    let set = try CtyValue.set([.string("a"), .unknown(.string)])
    #expect(set.range.minimumLength == 0)
    #expect(set.range.maximumLength == nil)
    #expect(try CtyValue.set([.unknown(.string)]).range.minimumLength == 1)
  }

  @Test func dynamicPseudoTypeRange() {
    let range = CtyValue.dynamic.range
    #expect(range.type == .dynamic)
    #expect(range.lowerBound == .unbounded)
    #expect(range.upperBound == .unbounded)
    #expect(range.stringPrefix == nil)
    #expect(range.minimumLength == 0)
    #expect(range.maximumLength == nil)
  }

  @Test func includes() throws {
    let unknownBool = CtyValue.unknown(.bool).refinedAsNotNull()

    let null = CtyValue.null(.string).range
    #expect(null.includes(.null(.string)) == .true)
    #expect(null.includes(.string("a")) == .false)

    let notNull = CtyValue.unknown(.string).refined {
      $0.excludeNull()
      $0.requirePrefix(exactly: "ab")
    }
    .range
    #expect(notNull.includes(.null(.string)) == .false)
    #expect(notNull.includes(.string("abc")) == unknownBool)
    #expect(notNull.includes(.string("xbc")) == .false)
    #expect(notNull.includes(.number(1)) == .false)
    // The dynamic pseudo-type does not conform to string.
    #expect(notNull.includes(.dynamic) == .false)
    #expect(CtyValue.dynamic.range.includes(.dynamic) == unknownBool)
    #expect(CtyValue.unknown(.string).range.includes(.null(.string)) == .true)

    let number = CtyValue.unknown(.number).refined {
      $0.limitNumber(from: .inclusive(.number(1)))
      $0.limitNumber(to: .exclusive(.number(5)))
    }.range
    #expect(number.includes(.number(1)) == unknownBool)
    #expect(number.includes(.number(0)) == .false)
    #expect(number.includes(.number(5)) == .false)
    #expect(number.includes(.number(4.5)) == unknownBool)

    let list = CtyValue.unknown(.list(.string)).refined {
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...2)
    }.range
    #expect(list.includes(.emptyList(of: .string)) == .false)
    #expect(try list.includes(.list([.string("a")])) == unknownBool)
    #expect(try list.includes(.list([.string("a"), .string("b"), .string("c")])) == .false)
    #expect(list.includes(.unknown(.list(.string))) == unknownBool)
  }

  @Test func refinementsOfAnUnknownDecideComparisons() {
    // A range that excludes a known value proves inequality, which Equals
    // uses. Includes uses the comparisons, so this checks them through
    // the public interface.
    let positive = CtyValue.unknown(.number).refined {
      $0.limitNumber(from: .exclusive(.number(0)))
    }
    #expect(positive.range.includes(.number(-1)) == .false)
    #expect(positive.range.includes(.number(0)) == .false)
    let atLeastTen = positive.refined { $0.limitNumber(from: .inclusive(.number(10))) }
    #expect(atLeastTen.range.lowerBound == .inclusive(.number(10)))
  }

  @Test func hasElementGivesANotNullUnknownResult() throws {
    let set = try CtyValue.set([.string("a"), .unknown(.string)])
    #expect(set.contains(.string("b")) == .unknown(.bool).refinedAsNotNull())
    #expect(
      CtyValue.unknown(.set(.string)).contains(.string("b")) == .unknown(.bool).refinedAsNotNull())
  }
}
