import Foundation
import NIOCore
import Synchronization

/// Brings events from any thread to the one thread that acts on them, in the order they came.
/// A region and its cities stay on that thread, so nothing in them needs a lock.
public final class Inbox<Event: Sendable>: Sendable {
    private let waiting = Mutex(CircularBuffer<Event>())
    private let arrived = DispatchSemaphore(value: 0)

    public init() {}

    public func put(_ event: Event) {
        waiting.withLock { $0.append(event) }
        arrived.signal()
    }

    /// The next event, if there's one already.
    public func next() -> Event? {
        guard arrived.wait(timeout: .now()) == .success else { return nil }
        return waiting.withLock { $0.removeFirst() }
    }

    /// The next event, waiting for one until `deadline`. Nil once that has passed, even with
    /// events left, so a flood of them can't hold up the clock.
    public func next(before deadline: DispatchTime) -> Event? {
        guard DispatchTime.now() < deadline, arrived.wait(timeout: deadline) == .success else { return nil }
        return waiting.withLock { $0.removeFirst() }
    }
}

/// Counts from 1, on any thread.
final class ManagedCounter: Sendable {
    private let last = Atomic(0)

    func next() -> Int { last.add(1, ordering: .relaxed).newValue }
}
