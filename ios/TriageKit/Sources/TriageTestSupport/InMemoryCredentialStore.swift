import Foundation
import TriageApplication
import TriageDomain

/// A credential store kept in memory, for the tests. It can be told to fail when saving, or when
/// loading (the Keychain of a locked iPhone).
public final class InMemoryCredentialStore: CredentialStore, @unchecked Sendable {
    public struct SaveFailed: Error {}
    public struct LoadFailed: Error {}

    private let lock = NSLock()
    private var session: Session?
    private var failsOnSave: Bool
    private var failsOnLoad: Bool

    public init(session: Session? = nil, failsOnSave: Bool = false, failsOnLoad: Bool = false) {
        self.session = session
        self.failsOnSave = failsOnSave
        self.failsOnLoad = failsOnLoad
    }

    /// What is stored right now.
    public var stored: Session? {
        locked { session }
    }

    public func load() throws -> Session? {
        try locked {
            if failsOnLoad {
                throw LoadFailed()
            }

            return session
        }
    }

    public func save(_ session: Session) throws {
        try locked {
            if failsOnSave {
                throw SaveFailed()
            }

            self.session = session
        }
    }

    public func clear() throws {
        locked { session = nil }
    }

    private func locked<Value>(_ body: () throws -> Value) rethrows -> Value {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
