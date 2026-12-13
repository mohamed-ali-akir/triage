import Foundation
import TriageDomain

/// Gives the token of the stored session to an authorised call, and forgets the session as soon
/// as it is no longer valid: expired on the device, or refused by the server (HTTP 401).
///
/// Every use case that needs a token goes through it, so none can forget to clear a dead session.
public struct SessionKeeper: Sendable {
    private let store: any CredentialStore
    private let now: @Sendable () -> Date

    public init(store: any CredentialStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.now = now
    }

    /// The stored session if it is still valid; an expired one is cleared. A store that cannot be
    /// read gives no session.
    public func currentSession() -> Session? {
        try? validSession()
    }

    func authorized<Value: Sendable>(_ call: (AccessToken) async throws -> Value) async throws -> Value {
        // A store that cannot be read (the Keychain of a locked iPhone) is not an expired session:
        // the error is shown and the session is kept.
        guard let session = try validSession() else {
            throw TriageError.sessionExpired
        }

        do {
            return try await call(session.token)
        } catch TriageError.sessionExpired {
            // Only this token is dead: a session opened since then by a new login is kept.
            if (try? store.load())?.token == session.token {
                try? store.clear()
            }
            throw TriageError.sessionExpired
        }
    }

    private func validSession() throws -> Session? {
        let stored: Session?
        do {
            stored = try store.load()
        } catch {
            throw TriageError.storageUnavailable
        }

        guard let session = stored else {
            return nil
        }

        if session.isExpired(at: now()) {
            try? store.clear()
            return nil
        }

        return session
    }
}
