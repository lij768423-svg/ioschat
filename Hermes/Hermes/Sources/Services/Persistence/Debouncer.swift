import Foundation

/// Trailing-edge debouncer. Call `schedule { ... }` rapidly; the block runs
/// exactly once after `delay` seconds of quiet. `cancel()` to drop a pending call.
actor Debouncer {
    private let delay: TimeInterval
    private var task: Task<Void, Never>?

    init(delay: TimeInterval) {
        self.delay = delay
    }

    func schedule(_ block: @escaping @Sendable () async -> Void) {
        task?.cancel()
        task = Task { [delay] in
            do {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            } catch {
                return  // cancelled
            }
            await block()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
