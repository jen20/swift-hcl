// Types, values and the HCL syntax can nest to any depth, so the recursive
// functions on them run with their stack on the heap.

/// A computation that gives a `Value`, and that can call other computations
/// without growing the system stack.
///
/// Write a recursive function so that it returns a `Trampoline` instead of
/// its result. Start its body with ``later(_:)``, so that a call only builds
/// a step and runs nothing. Use the result of a call with ``then(_:)`` or
/// ``map(_:)``. For a loop whose body calls such a function, use
/// ``forEach(_:_:)``, ``allSatisfy(_:_:)`` or ``loop(_:)``. ``run()`` keeps the
/// pending continuations in an array, so the depth of the recursion costs
/// heap memory, not stack.
///
/// The body of a function must start with ``later(_:)`` if it can call
/// itself again before it returns its step. Otherwise its calls nest on the
/// system stack while the steps are built. The parser does this in every
/// function, because the parser state changes as the steps run.
package struct Trampoline<Value> {
  fileprivate let step: TrampolineStep

  fileprivate init(_ step: TrampolineStep) {
    self.step = step
  }

  /// A computation that gives the value.
  package static func value(_ value: Value) -> Trampoline {
    Trampoline(.done(value))
  }

  /// A computation that calls `body` when it runs, and then runs the
  /// computation that `body` gives.
  package static func later(_ body: @escaping () -> Trampoline<Value>) -> Trampoline {
    Trampoline(.thunk { body().step })
  }

  /// The computation that runs this one, then the one that `next` gives
  /// for its value.
  package func then<Next>(_ next: @escaping (Value) -> Trampoline<Next>) -> Trampoline<Next> {
    Trampoline<Next>(.then(step, { next($0 as! Value).step }))
  }

  /// The computation that runs this one, then gives `transform` of its
  /// value.
  package func map<Next>(_ transform: @escaping (Value) -> Next) -> Trampoline<Next> {
    Trampoline<Next>(.then(step, { .done(transform($0 as! Value)) }))
  }

  /// Runs the computation and gives its value.
  package func run() -> Value {
    var frames: [TrampolineFrame] = []
    var current = step
    while true {
      switch current {
      case .done(let value):
        var next: TrampolineStep?
        while next == nil, let frame = frames.popLast() {
          switch frame {
          case .then(let body):
            next = body(value)
          case .loop(let body):
            if value as! Bool {
              frames.append(frame)
              next = body()
            } else {
              next = .done(())
            }
          }
        }
        guard let next else { return value as! Value }
        current = next
      case .thunk(let body):
        current = body()
      case .then(let inner, let body):
        frames.append(.then(body))
        current = inner
      case .loop(let body):
        frames.append(.loop(body))
        current = body()
      }
    }
  }
}

extension Trampoline where Value == Void {
  /// The computation that runs `body` again and again while it gives
  /// `true`. It is the heap-stack form of a loop whose body calls
  /// a recursive function.
  package static func loop(_ body: @escaping () -> Trampoline<Bool>) -> Trampoline<Void> {
    Trampoline(.loop { body().step })
  }

  /// A computation that has nothing to do.
  package static var done: Trampoline<Void> { .value(()) }

  /// The computation that runs `body` for each element, in order.
  package static func forEach<Elements: Sequence>(
    _ elements: Elements, _ body: @escaping (Elements.Element) -> Trampoline<Void>
  ) -> Trampoline<Void> {
    .later {
      var iterator = elements.makeIterator()
      return loop {
        guard let element = iterator.next() else { return .value(false) }
        return body(element).map { true }
      }
    }
  }
}

extension Trampoline where Value == Bool {
  /// The computation that runs `body` for each element, in order, until it
  /// gives `false`. It gives `true` if `body` gave `true` for every element.
  package static func allSatisfy<Elements: Sequence>(
    _ elements: Elements, _ body: @escaping (Elements.Element) -> Trampoline<Bool>
  ) -> Trampoline<Bool> {
    .later {
      var iterator = elements.makeIterator()
      var satisfied = true
      return Trampoline<Void>.loop {
        guard let element = iterator.next() else { return .value(false) }
        return body(element).map {
          satisfied = $0
          return $0
        }
      }.map { satisfied }
    }
  }
}

/// A pending continuation of a running computation.
private enum TrampolineFrame {
  case then((Any) -> TrampolineStep)
  case loop(() -> TrampolineStep)
}

/// One step of a computation, with its value type erased.
private indirect enum TrampolineStep {
  case done(Any)
  case thunk(() -> TrampolineStep)
  case then(TrampolineStep, (Any) -> TrampolineStep)
  case loop(() -> TrampolineStep)
}
