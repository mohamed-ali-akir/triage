import Foundation
import TriageDomain

/// Logs the technician in and keeps the session on the device.
public struct LogIn: Sendable {
    private let gateway: any AuthGateway
    private let store: any CredentialStore

    public init(gateway: any AuthGateway, store: any CredentialStore) {
        self.gateway = gateway
        self.store = store
    }

    /// - Parameter code: the code of the two-factor authentication, when the server asked for it.
    public func execute(email: String, password: String, code: String?, deviceName: String) async throws -> Session {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = code?.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !email.isEmpty else {
            throw TriageError.rejected(.emailRequired)
        }

        // Like the `required` rule of Laravel, a password made of spaces is missing. It is still sent
        // as typed: spaces can be part of a real password.
        guard !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TriageError.rejected(.passwordRequired)
        }

        let credentials = Credentials(
            email: email,
            password: password,
            code: code?.isEmpty == false ? code : nil,
            deviceName: deviceName
        )
        let session = try await gateway.logIn(credentials)

        do {
            try store.save(session)
        } catch {
            throw TriageError.storageUnavailable
        }

        return session
    }
}

/// Logs the technician out. The session is forgotten on the device first, so that it is gone even
/// if the request to revoke the token fails or is cancelled.
public struct LogOut: Sendable {
    private let gateway: any AuthGateway
    private let store: any CredentialStore

    public init(gateway: any AuthGateway, store: any CredentialStore) {
        self.gateway = gateway
        self.store = store
    }

    public func execute() async {
        let session = try? store.load()
        try? store.clear()

        if let session {
            try? await gateway.logOut(token: session.token)
        }
    }
}

/// Finds the session kept by a previous launch, if it is still valid.
public struct RestoreSession: Sendable {
    private let keeper: SessionKeeper

    public init(keeper: SessionKeeper) {
        self.keeper = keeper
    }

    public func execute() -> Session? {
        keeper.currentSession()
    }
}
