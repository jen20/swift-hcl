// The Swift runtime releases a nested value with one function call for
// each level, on the system stack, so the release of a deeply nested
// value can overflow the stack. A node holds its children in a
// ReleaseSlot, whose release gives them to a queue on the heap, so the
// release of a tree takes the same stack at any depth.

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Musl)
  import Musl
#elseif canImport(Android)
  import Android
#elseif canImport(wasi_pthread)
  // WASILibc does not export the functions of pthread.h.
  import wasi_pthread
#endif

/// The children of a node, whose release does not recurse.
///
/// A node class keeps each child, or each collection of children, in a
/// `let` slot. When the node is released, Swift destroys the slot. The
/// slot moves its value to the queue of ``DeferredRelease``, so the queue
/// holds the only reference to the children, and the node is released
/// with no children. The queue releases the children one at a time, and
/// the slots of the children add their own children to the queue.
///
/// The slot is not copyable, so it is the only owner of its value. The
/// move works only if no copy of the value is alive while the queue
/// empties: a copy that the release keeps is released after the queue is
/// empty, and that release recurses.
package struct ReleaseSlot<Value>: ~Copyable {
  @usableFromInline
  let storage: Storage

  /// A slot that holds the value.
  @inlinable
  package init(_ value: Value) {
    storage = Storage(value: value)
  }

  /// The value in the slot.
  @inlinable
  package var value: Value {
    storage.value!
  }

  deinit {
    if let value = storage.take() {
      DeferredRelease.release(consume value)
    }
  }

  /// The value of a slot. A consuming method can change it, so the
  /// `deinit` of the slot can move the value out without a copy.
  @usableFromInline
  struct Storage: ~Copyable {
    @usableFromInline
    var value: Value?

    @inlinable
    init(value: Value) {
      self.value = value
    }

    consuming func take() -> Value? {
      value.take()
    }
  }
}

extension ReleaseSlot: Sendable where Value: Sendable {}

extension ReleaseSlot.Storage: Sendable where Value: Sendable {}

/// Releases values one at a time from a queue on the heap, so that the
/// release of a deeply nested value does not recurse on the system stack.
///
/// Each thread has its own queue. The first release on a thread empties
/// the queue. A release that the emptying causes, at any depth, only adds
/// its values to the queue and returns. So the stack of the thread stays a
/// few calls deep at any depth of nesting.
///
/// The values are released on the thread that releases their container,
/// as without the queue. Only the order of the releases changes.
package enum DeferredRelease {
  /// Releases the value through the queue of this thread.
  ///
  /// The caller must give up its own copy, so that the queue holds the
  /// only reference to the value.
  package static func release(_ value: consuming Any) {
    let queue = Queue.current
    queue.pending.append(value)
    guard !queue.isEmptying else { return }

    queue.isEmptying = true
    // Each value is released after popLast returns, so a release that
    // adds to the queue does not overlap the access to the queue.
    while queue.pending.popLast() != nil {}
    queue.isEmptying = false
  }

  /// The values of one thread that wait to be released.
  ///
  /// It is a class because the thread-local key holds a pointer to it.
  private final class Queue {
    var pending: [Any] = []
    var isEmptying = false

    /// The key of the queue of each thread. When a thread exits, the
    /// system calls `releaseQueue` with the queue of the thread.
    static let key: pthread_key_t = {
      var key = pthread_key_t()
      // The destructor gets a non-optional pointer on Darwin and an
      // optional pointer on Linux, so `releaseQueue` takes an optional.
      let result = pthread_key_create(&key) { releaseQueue($0) }
      precondition(result == 0, "pthread_key_create failed with error \(result)")
      return key
    }()

    /// The queue of the current thread.
    static var current: Queue {
      if let pointer = pthread_getspecific(key) {
        return Unmanaged<Queue>.fromOpaque(pointer).takeUnretainedValue()
      }
      let queue = Queue()
      pthread_setspecific(key, Unmanaged.passRetained(queue).toOpaque())
      return queue
    }

    /// Releases the queue of a thread that exits.
    static func releaseQueue(_ pointer: UnsafeMutableRawPointer?) {
      guard let pointer else { return }
      Unmanaged<Queue>.fromOpaque(pointer).release()
    }
  }
}
