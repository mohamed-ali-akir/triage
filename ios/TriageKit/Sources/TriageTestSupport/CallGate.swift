/// Keeps the calls of a fake gateway waiting until the test opens it again: the test can then
/// look at a screen while its request is under way, or try a second action at the same time.
public actor CallGate {
    private var isClosed = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    public init() {}

    /// From now on, every call waits.
    public func close() {
        isClosed = true
    }

    /// Lets the waiting calls go on, and the next ones through.
    public func open() {
        isClosed = false
        let released = waiting
        waiting = []

        for continuation in released {
            continuation.resume()
        }
    }

    /// Returns at once when the gate is open; otherwise waits until it opens.
    public func pass() async {
        guard isClosed else {
            return
        }

        await withCheckedContinuation { continuation in
            waiting.append(continuation)
        }
    }
}
