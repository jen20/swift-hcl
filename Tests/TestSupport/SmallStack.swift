import Foundation
import Synchronization

/// Runs `body` with `input` on a thread with a 512 KiB stack, and gives its
/// result. Tests use it to show that code does not recurse to the depth of
/// its input.
///
/// The thread must not free a deep input. The release of nested arrays
/// recurses, and a thread releases its closure as it exits, after it has
/// resumed the caller, so a closure that captured the input could hold the
/// last copy and run out of the small stack. The thread takes the input
/// from a box instead, and empties the box before it resumes the caller.
/// This function keeps its own copy until the thread has resumed it, so
/// the input is freed on the stack of the caller.
///
/// WASI has no threads, so `body` runs on the stack of the caller there. CI
/// links the tests for WASM with a stack of 512 KiB.
public func onSmallStack<Input: Sendable, Result: Sendable>(
  _ input: Input, _ body: @escaping @Sendable (Input) -> Result
) async -> Result {
  #if os(WASI)
    return body(input)
  #else
    let box = Box(input)
    let result = await withCheckedContinuation {
      (continuation: CheckedContinuation<Result, Never>) in
      let thread = Thread {
        let result = box.take(body)
        continuation.resume(returning: result)
      }
      thread.stackSize = 512 * 1024
      thread.start()
    }
    withExtendedLifetime(input) {}
    return result
  #endif
}

#if !os(WASI)
  /// A value that one thread hands to another.
  private final class Box<Value: Sendable>: Sendable {
    private let value: Mutex<Value?>

    init(_ value: Value) {
      self.value = Mutex(value)
    }

    /// Empties the box, then calls `body` with the value.
    func take<Result>(_ body: (Value) -> Result) -> Result {
      body(value.withLock { $0.take() }!)
    }
  }
#endif
