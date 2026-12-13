import TriageDomain

// The ports of the application: what the use cases need from the outside world. The use cases
// call them; the adapters (the API client, the Keychain) implement them. Every method throws a
// `TriageError`.

/// Exchanges credentials for a session, and revokes it.
public protocol AuthGateway: Sendable {
    func logIn(_ credentials: Credentials) async throws -> Session
    func logOut(token: AccessToken) async throws
}

/// The tickets assigned to the technician who holds the token.
public protocol TicketGateway: Sendable {
    func tickets(status: TicketStatusFilter?, page: Int, token: AccessToken) async throws -> TicketPage
    func ticket(id: Int, token: AccessToken) async throws -> TicketDetail
    func changeStatus(ticketID: Int, to status: String, token: AccessToken) async throws -> TicketSummary
    func postMessage(ticketID: Int, body: String, isInternal: Bool, token: AccessToken) async throws -> Message
}

/// Where the session is kept between two launches of the application.
public protocol CredentialStore: Sendable {
    func load() throws -> Session?
    func save(_ session: Session) throws
    func clear() throws
}
