import Foundation
import Synchronization

/// Work done on a thread of its own, for the frame loop to pick up when it's finished.
final class InBackground<Value: Sendable>: Sendable {
    private let finished = Mutex<Value?>(nil)

    init(_ work: @escaping @Sendable () -> Value) {
        Thread.detachNewThread { [self] in
            let value = work()
            finished.withLock { $0 = value }
        }
    }

    /// What the work came to, or nil while it's under way.
    var value: Value? { finished.withLock { $0 } }
}
