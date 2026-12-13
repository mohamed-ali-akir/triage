import Foundation
import TriageApplication
import TriageDomain

/// The client of the REST API v1 of Triage: it implements the gateways of the application.
///
/// It builds the requests, decodes the answers and turns each HTTP status into a `TriageError`.
/// It never logs anything: a request carries the token, an answer carries personal data.
public struct TriageAPIClient: AuthGateway, TicketGateway {
    private let baseURL: URL
    private let http: any HTTPClient

    /// - Parameter baseURL: the address of the API with its trailing slash, such as
    ///   `https://support.example.com/api/v1/`.
    public init(baseURL: URL, http: any HTTPClient) {
        self.baseURL = baseURL
        self.http = http
    }

    // MARK: AuthGateway

    public func logIn(_ credentials: Credentials) async throws -> Session {
        let payload = LoginPayload(
            email: credentials.email,
            password: credentials.password,
            deviceName: credentials.deviceName,
            code: credentials.code
        )
        let response: LoginResponse = try await send(.post, "login", body: payload, token: nil)

        return Session(
            token: AccessToken(response.token),
            expiresAt: response.expiresAt,
            technician: response.user.technician
        )
    }

    public func logOut(token: AccessToken) async throws {
        _ = try await perform(request(.post, "logout", query: [], body: nil, token: token))
    }

    // MARK: TicketGateway

    public func tickets(status: TicketStatusFilter?, page: Int, token: AccessToken) async throws -> TicketPage {
        var query = [URLQueryItem(name: "page", value: String(page))]
        if let status {
            query.insert(URLQueryItem(name: "status", value: status.rawValue), at: 0)
        }
        let data = try await perform(request(.get, "tickets", query: query, body: nil, token: token))
        let page = try decode(TicketPageDTO.self, from: data)

        return TicketPage(
            tickets: page.data.map(\.summary),
            currentPage: page.meta.currentPage,
            lastPage: page.meta.lastPage,
            total: page.meta.total
        )
    }

    public func ticket(id: Int, token: AccessToken) async throws -> TicketDetail {
        let data = try await perform(request(.get, "tickets/\(id)", query: [], body: nil, token: token))
        // The detail is the summary with more fields, in the same object.
        let summary = try decode(DataEnvelope<TicketDTO>.self, from: data).data.summary

        return try decode(DataEnvelope<TicketDetailDTO>.self, from: data).data.detail(of: summary)
    }

    public func changeStatus(ticketID: Int, to status: String, token: AccessToken) async throws -> TicketSummary {
        let ticket: DataEnvelope<TicketDTO> = try await send(
            .patch,
            "tickets/\(ticketID)/status",
            body: StatusPayload(status: status),
            token: token
        )

        return ticket.data.summary
    }

    public func postMessage(ticketID: Int, body: String, isInternal: Bool, token: AccessToken) async throws -> Message {
        let message: DataEnvelope<MessageDTO> = try await send(
            .post,
            "tickets/\(ticketID)/messages",
            body: MessagePayload(body: body, isInternal: isInternal),
            token: token
        )

        return message.data.message
    }

    // MARK: Requests

    private func send<Payload: Encodable, Answer: Decodable>(
        _ method: HTTPRequest.Method,
        _ path: String,
        body payload: Payload,
        token: AccessToken?
    ) async throws -> Answer {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let body = try encoder.encode(payload)
        let data = try await perform(request(method, path, query: [], body: body, token: token))

        return try decode(Answer.self, from: data)
    }

    private func request(
        _ method: HTTPRequest.Method,
        _ path: String,
        query: [URLQueryItem],
        body: Data?,
        token: AccessToken?
    ) throws -> HTTPRequest {
        guard
            let relative = URL(string: path, relativeTo: baseURL),
            var components = URLComponents(url: relative.absoluteURL, resolvingAgainstBaseURL: false)
        else {
            throw TriageError.unexpectedResponse
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw TriageError.unexpectedResponse
        }

        var headers = ["Accept": "application/json"]
        if body != nil {
            headers["Content-Type"] = "application/json"
        }
        if let token {
            headers["Authorization"] = "Bearer \(token.rawValue)"
        }

        return HTTPRequest(method: method, url: url, headers: headers, body: body)
    }

    /// Sends the request and returns the body of a successful answer; any other answer becomes
    /// the matching `TriageError`.
    private func perform(_ request: HTTPRequest) async throws -> Data {
        let response: HTTPResponse
        do {
            response = try await http.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw TriageError.offline
        }

        if (200..<300).contains(response.status) {
            return response.body
        }

        throw Self.error(for: response)
    }

    static func error(for response: HTTPResponse) -> TriageError {
        let body = try? JSONDecoder().decode(ErrorBody.self, from: response.body)
        let message = body?.message ?? ""

        switch response.status {
        case 401:
            return .sessionExpired
        case 403:
            return .forbidden(message: message)
        case 404:
            return .notFound
        case 422:
            return .invalid(message: message, fieldErrors: body?.errors ?? [:])
        case 429:
            return .rateLimited(retryAfterSeconds: response.headers["retry-after"].flatMap { Int($0) })
        case 500..<600:
            return .server(status: response.status)
        default:
            return .unexpectedResponse
        }
    }

    private func decode<Answer: Decodable>(_ type: Answer.Type, from data: Data) throws -> Answer {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw TriageError.unexpectedResponse
        }
    }
}
