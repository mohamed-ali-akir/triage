import TriageApplication
import TriageDomain

/// An authentication gateway that answers what the test prepared and records what it received.
public actor FakeAuthGateway: AuthGateway {
    public private(set) var receivedCredentials: [Credentials] = []
    public private(set) var revokedTokens: [AccessToken] = []

    /// Closed by a test, it keeps the calls waiting.
    public nonisolated let gate = CallGate()

    private var logInResults: [Result<Session, TriageError>]
    private var logOutError: TriageError?

    public init(logInResults: [Result<Session, TriageError>] = [], logOutError: TriageError? = nil) {
        self.logInResults = logInResults
        self.logOutError = logOutError
    }

    public func logIn(_ credentials: Credentials) async throws -> Session {
        receivedCredentials.append(credentials)

        guard !logInResults.isEmpty else {
            throw TriageError.unexpectedResponse
        }

        let result = logInResults.removeFirst()
        await gate.pass()

        return try result.get()
    }

    public func logOut(token: AccessToken) async throws {
        revokedTokens.append(token)
        await gate.pass()

        if let logOutError {
            throw logOutError
        }
    }
}

/// A ticket gateway that answers what the test prepared and records every call.
public actor FakeTicketGateway: TicketGateway {
    public enum Call: Hashable, Sendable {
        case tickets(status: TicketStatusFilter?, page: Int, token: AccessToken)
        case ticket(id: Int, token: AccessToken)
        case changeStatus(ticketID: Int, status: String, token: AccessToken)
        case postMessage(ticketID: Int, body: String, isInternal: Bool, token: AccessToken)
    }

    public private(set) var calls: [Call] = []

    /// Closed by a test, it keeps the calls waiting (once they are recorded in `calls`).
    public nonisolated let gate = CallGate()

    private var ticketsResults: [Result<TicketPage, TriageError>] = []
    private var ticketResults: [Result<TicketDetail, TriageError>] = []
    private var changeStatusResult: Result<TicketSummary, TriageError> = .failure(.unexpectedResponse)
    private var postMessageResult: Result<Message, TriageError> = .failure(.unexpectedResponse)

    public init() {}

    /// The answers to the next calls of `tickets`, in order; the last one is repeated.
    public func willReturnTickets(_ results: Result<TicketPage, TriageError>...) {
        ticketsResults = results
    }

    /// The answers to the next calls of `ticket`, in order; the last one is repeated.
    public func willReturnTicket(_ results: Result<TicketDetail, TriageError>...) {
        ticketResults = results
    }

    public func willReturnStatusChange(_ result: Result<TicketSummary, TriageError>) {
        changeStatusResult = result
    }

    public func willReturnMessage(_ result: Result<Message, TriageError>) {
        postMessageResult = result
    }

    public func tickets(status: TicketStatusFilter?, page: Int, token: AccessToken) async throws -> TicketPage {
        calls.append(.tickets(status: status, page: page, token: token))
        let result = Self.next(from: &ticketsResults)
        await gate.pass()

        return try result.get()
    }

    public func ticket(id: Int, token: AccessToken) async throws -> TicketDetail {
        calls.append(.ticket(id: id, token: token))
        let result = Self.next(from: &ticketResults)
        await gate.pass()

        return try result.get()
    }

    public func changeStatus(ticketID: Int, to status: String, token: AccessToken) async throws -> TicketSummary {
        calls.append(.changeStatus(ticketID: ticketID, status: status, token: token))
        let result = changeStatusResult
        await gate.pass()

        return try result.get()
    }

    public func postMessage(ticketID: Int, body: String, isInternal: Bool, token: AccessToken) async throws -> Message {
        calls.append(.postMessage(ticketID: ticketID, body: body, isInternal: isInternal, token: token))
        let result = postMessageResult
        await gate.pass()

        return try result.get()
    }

    /// The first prepared answer, removed unless it is the last one; nothing prepared is an error.
    private static func next<Value>(from results: inout [Result<Value, TriageError>]) -> Result<Value, TriageError> {
        guard let first = results.first else {
            return .failure(.unexpectedResponse)
        }

        if results.count > 1 {
            results.removeFirst()
        }

        return first
    }
}
