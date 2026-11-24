/// A computation that gives a `Value` or throws, and that can call other
/// computations without growing the system stack. It is a ``Trampoline``
/// that can throw.
///
/// Write a recursive function so that it returns a `Deferred` instead of
/// its result, and call itself through ``then(_:)``. ``run()`` keeps the
/// pending continuations in an array, so the depth of the recursion costs
/// heap memory, not stack.
struct Deferred<Value> {
  fileprivate let step: DeferredStep

  fileprivate init(_ step: DeferredStep) {
    self.step = step
  }

  /// A computation that gives the value.
  static func value(_ value: Value) -> Deferred {
    Deferred(.done(value))
  }

  /// A computation that throws the error.
  static func error(_ error: any Error) -> Deferred {
    Deferred(.thunk { throw error })
  }

  /// A computation that calls `body` when it runs, and then runs the
  /// computation that `body` gives.
  static func later(_ body: @escaping () throws -> Deferred<Value>) -> Deferred {
    Deferred(.thunk { try body().step })
  }

  /// The computation that runs this one, then the one that `next` gives
  /// for its value.
  func then<Next>(_ next: @escaping (Value) throws -> Deferred<Next>) -> Deferred<Next> {
    Deferred<Next>(.then(step, { try next($0 as! Value).step }))
  }

  /// The computation that runs this one, then gives `transform` of its
  /// value.
  func map<Next>(_ transform: @escaping (Value) throws -> Next) -> Deferred<Next> {
    Deferred<Next>(.then(step, { .done(try transform($0 as! Value)) }))
  }

  /// The computation that runs this one, and throws `transform` of an
  /// error that it throws.
  func mapError(_ transform: @escaping (any Error) -> any Error) -> Deferred {
    Deferred(.recover(step, { throw transform($0) }))
  }

  /// Runs the computation and gives its value.
  func run() throws -> Value {
    var frames: [DeferredFrame] = []
    var current = step
    while true {
      do {
        switch current {
        case .done(let value):
          var next: DeferredStep?
          while next == nil, let frame = frames.popLast() {
            if case .then(let body) = frame { next = try body(value) }
          }
          guard let next else { return value as! Value }
          current = next
        case .thunk(let body):
          current = try body()
        case .then(let inner, let body):
          frames.append(.then(body))
          current = inner
        case .recover(let inner, let handler):
          frames.append(.recover(handler))
          current = inner
        }
      } catch {
        // Unwind to the nearest handler. The handler can throw again, and
        // then the unwind goes on from there.
        var failure = error
        var next: DeferredStep?
        while next == nil, let frame = frames.popLast() {
          guard case .recover(let handler) = frame else { continue }
          do {
            next = try handler(failure)
          } catch {
            failure = error
          }
        }
        guard let next else { throw failure }
        current = next
      }
    }
  }
}

extension Deferred {
  /// The computation that runs the trampoline, which cannot throw.
  ///
  /// The trampoline runs inside a step of this computation, so a deferred
  /// computation must not be a part of it.
  init(_ trampoline: Trampoline<Value>) {
    self.init(.thunk { .done(trampoline.run()) })
  }
}

extension Deferred where Value == Void {
  /// The computation that runs `body` for each element, in order.
  static func forEach<Elements: Sequence>(
    _ elements: Elements, _ body: @escaping (Elements.Element) throws -> Deferred<Void>
  ) -> Deferred<Void> {
    .later {
      var iterator = elements.makeIterator()
      func next() throws -> Deferred<Void> {
        guard let element = iterator.next() else { return .value(()) }
        return try body(element).then { try next() }
      }
      return try next()
    }
  }
}

/// A pending continuation of a running deferred computation.
private enum DeferredFrame {
  case then((Any) throws -> DeferredStep)
  case recover((any Error) throws -> DeferredStep)
}

/// One step of a deferred computation, with its value type erased.
private indirect enum DeferredStep {
  case done(Any)
  case thunk(() throws -> DeferredStep)
  case then(DeferredStep, (Any) throws -> DeferredStep)
  case recover(DeferredStep, (any Error) throws -> DeferredStep)
}
