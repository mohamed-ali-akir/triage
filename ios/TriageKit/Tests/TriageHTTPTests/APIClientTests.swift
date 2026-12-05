import Foundation
import Testing
import TriageDomain

@testable import TriageHTTP

private let baseURL = URL(string: "https://support.example.com/api/v1/")!
private let token = AccessToken("1|contract-token")

private func client(answering contract: String) throws -> (TriageAPIClient, FakeHTTPClient) {
    let http = try FakeHTTPClient.answering(contract)
    return (TriageAPIClient(baseURL: baseURL, http: http), http)
}

/// Every answer recorded by the Laravel contract test is decoded here: a field renamed on the
/// server fails these tests in the same pull request.
@Suite("Contract of the API")
struct ContractTests {
    @Test("Every recorded answer is covered by a test of this suite")
    func everyContractIsCovered() throws {
        let covered: Set<String> = [
            "login-success", "login-invalid-credentials", "login-two-factor-required",
            "login-not-technician", "login-too-many-attempts", "logout", "me",
            "tickets-index", "tickets-index-closed", "ticket-show", "ticket-show-forbidden",
            "ticket-show-not-found", "ticket-status-update", "ticket-status-forbidden-transition",
            "ticket-message-created", "ticket-message-invalid", "ticket-message-closed",
            "unauthenticated",
        ]

        #expect(try Contract.names() == covered)
    }

    @Test("A successful login gives the session of the technician")
    func logIn() async throws {
        let (api, http) = try client(answering: "login-success")
        let credentials = Credentials(
            email: "thomas.bernard@triage.test",
            password: "password",
            code: nil,
            deviceName: "iPhone de Thomas"
        )

        let session = try await api.logIn(credentials)

        #expect(session.token == AccessToken("1|contract-token"))
        #expect(session.expiresAt == Date(timeIntervalSince1970: 1_796_029_200))
        let thomas = Technician(id: 1, name: "Thomas Bernard", email: "thomas.bernard@triage.test")
        #expect(session.technician == thomas)

        let lastRequest = await http.lastRequest
        let request = try #require(lastRequest)
        #expect(request.method == .post)
        #expect(request.url.absoluteString == "https://support.example.com/api/v1/login")
        #expect(request.headers["Accept"] == "application/json")
        #expect(request.headers["Content-Type"] == "application/json")
        #expect(request.headers["Authorization"] == nil)
        let body = try #require(try jsonObject(request.body))
        #expect(body["email"] as? String == "thomas.bernard@triage.test")
        #expect(body["password"] as? String == "password")
        #expect(body["device_name"] as? String == "iPhone de Thomas")
        #expect(body["code"] == nil)
    }

    @Test("The code of the two-factor authentication is sent when given")
    func logInWithCode() async throws {
        let (api, http) = try client(answering: "login-success")

        let credentials = Credentials(email: "a@triage.test", password: "p", code: "123456", deviceName: "iPhone")

        _ = try await api.logIn(credentials)

        let lastRequest = await http.lastRequest
        let body = try #require(try jsonObject(lastRequest?.body))
        #expect(body["code"] as? String == "123456")
    }

    @Test(
        "Each refused login becomes the matching error",
        arguments: [
            (
                "login-invalid-credentials",
                TriageError.invalid(
                    message: "Ces identifiants ne correspondent à aucun compte.",
                    fieldErrors: ["email": ["Ces identifiants ne correspondent à aucun compte."]]
                )
            ),
            (
                "login-two-factor-required",
                TriageError.invalid(
                    message: "Le code de double authentification est requis.",
                    fieldErrors: ["code": ["Le code de double authentification est requis."]]
                )
            ),
            (
                "login-not-technician",
                TriageError.forbidden(message: "L'application mobile est réservée aux techniciens.")
            ),
            ("login-too-many-attempts", TriageError.rateLimited(retryAfterSeconds: 60)),
        ]
    )
    func refusedLogin(contract: String, expected: TriageError) async throws {
        let (api, _) = try client(answering: contract)
        let credentials = Credentials(email: "a@triage.test", password: "p", code: nil, deviceName: "iPhone")

        await #expect(throws: expected) {
            try await api.logIn(credentials)
        }
    }

    @Test("The server asks for the code of the two-factor authentication")
    func twoFactorRequired() async throws {
        let (api, _) = try client(answering: "login-two-factor-required")
        let credentials = Credentials(email: "a@triage.test", password: "p", code: nil, deviceName: "iPhone")

        do {
            _ = try await api.logIn(credentials)
            Issue.record("The login should have been refused")
        } catch let error as TriageError {
            #expect(error.asksForTwoFactorCode)
        }
    }

    @Test("Logging out revokes the token")
    func logOut() async throws {
        let (api, http) = try client(answering: "logout")

        try await api.logOut(token: token)

        let lastRequest = await http.lastRequest
        let request = try #require(lastRequest)
        #expect(request.method == .post)
        #expect(request.url.absoluteString == "https://support.example.com/api/v1/logout")
        #expect(request.headers["Authorization"] == "Bearer 1|contract-token")
        #expect(request.body == nil)
    }

    @Test("The profile of the technician has the shape of the login")
    func profile() throws {
        let response = try Contract.response("me")
        struct Me: Decodable { let user: TechnicianDTO }

        let decoder = JSONDecoder()
        let me = try decoder.decode(Me.self, from: response.body)

        let thomas = Technician(id: 1, name: "Thomas Bernard", email: "thomas.bernard@triage.test")
        #expect(me.user.technician == thomas)
    }

    @Test("The list of tickets is decoded with its page")
    func tickets() async throws {
        let (api, http) = try client(answering: "tickets-index")

        let page = try await api.tickets(status: nil, page: 1, token: token)

        #expect(page.tickets.map(\.id) == [2, 1, 3])
        #expect(page.currentPage == 1)
        #expect(page.lastPage == 1)
        #expect(page.total == 3)
        #expect(!page.hasNextPage)

        let vpn = try #require(page.tickets.first { $0.id == 1 })
        #expect(vpn.title == "Impossible de se connecter au VPN depuis mon domicile")
        #expect(vpn.status == TicketStatus(value: "in_progress", label: "En cours"))
        #expect(vpn.priority?.level == .high)
        #expect(vpn.category == TicketCategory(id: 1, name: "Réseau"))
        #expect(vpn.requester == Person(id: 3, name: "Karim Benali"))
        #expect(vpn.assignee == Person(id: 1, name: "Thomas Bernard"))
        #expect(vpn.isLate)
        #expect(vpn.resolveDeadline == Date(timeIntervalSince1970: 1_795_266_480))
        #expect(page.tickets.last?.category == nil)

        let lastRequest = await http.lastRequest
        let request = try #require(lastRequest)
        #expect(request.method == .get)
        #expect(request.url.absoluteString == "https://support.example.com/api/v1/tickets?page=1")
        #expect(request.headers["Authorization"] == "Bearer 1|contract-token")
    }

    @Test("The filter and the page go in the query")
    func filteredTickets() async throws {
        let (api, http) = try client(answering: "tickets-index-closed")

        let page = try await api.tickets(status: .closed, page: 2, token: token)

        #expect(page.tickets.allSatisfy { $0.status.value == "closed" })
        let lastRequest = await http.lastRequest
        let request = try #require(lastRequest)
        #expect(request.url.absoluteString == "https://support.example.com/api/v1/tickets?status=closed&page=2")
    }

    @Test("A ticket is decoded with its thread and the statuses the server allows")
    func ticket() async throws {
        let (api, http) = try client(answering: "ticket-show")

        let detail = try await api.ticket(id: 1, token: token)

        #expect(detail.id == 1)
        #expect(detail.summary.title == "Impossible de se connecter au VPN depuis mon domicile")
        #expect(detail.description.hasPrefix("Depuis lundi"))
        #expect(detail.messages.map(\.id) == [1, 2, 3])
        #expect(detail.earlierMessagesCount == 0)
        #expect(detail.messages.map(\.isInternal) == [false, false, true])
        #expect(detail.messages.first?.author == Person(id: 3, name: "Karim Benali"))
        #expect(detail.messages.first?.createdAt == Date(timeIntervalSince1970: 1_795_240_920))
        #expect(detail.allowedStatuses.map(\.value) == ["waiting_user", "resolved"])
        #expect(detail.canReply)
        let lastRequest = await http.lastRequest
        #expect(lastRequest?.url.absoluteString == "https://support.example.com/api/v1/tickets/1")
    }

    @Test("A long thread says how many older messages the server left out")
    func ticketWithEarlierMessages() async throws {
        let recorded = try Contract.response("ticket-show")
        var file = try #require(try JSONSerialization.jsonObject(with: recorded.body) as? [String: Any])
        var data = try #require(file["data"] as? [String: Any])
        data["earlier_messages_count"] = 47
        file["data"] = data
        let body = try JSONSerialization.data(withJSONObject: file)
        let api = TriageAPIClient(
            baseURL: baseURL,
            http: FakeHTTPClient([HTTPResponse(status: 200, headers: recorded.headers, body: body)])
        )

        let detail = try await api.ticket(id: 1, token: token)

        #expect(detail.earlierMessagesCount == 47)
        #expect(detail.messages.map(\.id) == [1, 2, 3])
    }

    @Test("Changing the status sends its code and returns the updated ticket")
    func changeStatus() async throws {
        let (api, http) = try client(answering: "ticket-status-update")

        let ticket = try await api.changeStatus(ticketID: 2, to: "in_progress", token: token)

        #expect(ticket.id == 2)
        #expect(ticket.status == TicketStatus(value: "in_progress", label: "En cours"))
        let lastRequest = await http.lastRequest
        let request = try #require(lastRequest)
        #expect(request.method == .patch)
        #expect(request.url.absoluteString == "https://support.example.com/api/v1/tickets/2/status")
        let body = try #require(try jsonObject(request.body))
        #expect(body["status"] as? String == "in_progress")
    }

    @Test("Posting a message returns it as the server stored it")
    func postMessage() async throws {
        let (api, http) = try client(answering: "ticket-message-created")
        let text = "Le certificat est renouvelé : pouvez-vous réessayer de vous connecter ?"

        let message = try await api.postMessage(ticketID: 1, body: text, isInternal: false, token: token)

        #expect(message.id == 4)
        #expect(message.body == text)
        #expect(!message.isInternal)
        #expect(message.author == Person(id: 1, name: "Thomas Bernard"))
        #expect(message.createdAt == Date(timeIntervalSince1970: 1_795_424_400))
        let lastRequest = await http.lastRequest
        let request = try #require(lastRequest)
        #expect(request.method == .post)
        #expect(request.url.absoluteString == "https://support.example.com/api/v1/tickets/1/messages")
        let body = try #require(try jsonObject(request.body))
        #expect(body["body"] as? String == text)
        #expect(body["is_internal"] as? Bool == false)
    }

    @Test("An internal note is sent as such")
    func postInternalNote() async throws {
        let (api, http) = try client(answering: "ticket-message-created")

        _ = try await api.postMessage(ticketID: 1, body: "Note", isInternal: true, token: token)

        let lastRequest = await http.lastRequest
        let body = try #require(try jsonObject(lastRequest?.body))
        #expect(body["is_internal"] as? Bool == true)
    }

    @Test(
        "Each refused ticket action becomes the matching error",
        arguments: [
            (
                "ticket-show-forbidden",
                TriageError.forbidden(message: "Ce ticket n'est pas assigné à votre compte.")
            ),
            ("ticket-show-not-found", TriageError.notFound),
            ("unauthenticated", TriageError.sessionExpired),
        ]
    )
    func refusedTicket(contract: String, expected: TriageError) async throws {
        let (api, _) = try client(answering: contract)

        await #expect(throws: expected) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test("A forbidden transition keeps the message of the server")
    func forbiddenTransition() async throws {
        let (api, _) = try client(answering: "ticket-status-forbidden-transition")

        let message = "Transition interdite : « Assigné » vers « Résolu »."
        let expected = TriageError.invalid(message: message, fieldErrors: [:])

        await #expect(throws: expected) {
            try await api.changeStatus(ticketID: 2, to: "resolved", token: token)
        }
    }

    @Test(
        "Each refused message becomes the matching error",
        arguments: [
            (
                "ticket-message-invalid",
                TriageError.invalid(
                    message: "Le champ message est obligatoire.",
                    fieldErrors: ["body": ["Le champ message est obligatoire."]]
                )
            ),
            (
                "ticket-message-closed",
                TriageError.forbidden(message: "Ce ticket est clos : la discussion est fermée.")
            ),
        ]
    )
    func refusedMessage(contract: String, expected: TriageError) async throws {
        let (api, _) = try client(answering: contract)

        await #expect(throws: expected) {
            try await api.postMessage(ticketID: 1, body: "x", isInternal: false, token: token)
        }
    }
}

@Suite("Answers outside the contract")
struct UnexpectedAnswerTests {
    private func makeAPI(_ response: HTTPResponse) -> TriageAPIClient {
        TriageAPIClient(baseURL: baseURL, http: FakeHTTPClient([response]))
    }

    @Test("No answer at all means the device is offline")
    func offline() async {
        let api = TriageAPIClient(baseURL: baseURL, http: FakeHTTPClient(failingWith: NoResponse()))

        await #expect(throws: TriageError.offline) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test("A cancelled request stays cancelled")
    func cancelled() async {
        let api = TriageAPIClient(baseURL: baseURL, http: FakeHTTPClient(failingWith: CancellationError()))

        await #expect(throws: CancellationError.self) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test(
        "A failure of the server keeps its status",
        arguments: [500, 502, 503]
    )
    func serverError(status: Int) async {
        let api = makeAPI(HTTPResponse(status: status, headers: [:], body: Data("<html>".utf8)))

        await #expect(throws: TriageError.server(status: status)) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test("A page that is not JSON is an unexpected answer")
    func notJSON() async {
        let api = makeAPI(HTTPResponse(status: 200, headers: [:], body: Data("<html>".utf8)))

        await #expect(throws: TriageError.unexpectedResponse) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test("A status the API never sends is an unexpected answer")
    func unknownStatus() async {
        let api = makeAPI(HTTPResponse(status: 418, headers: [:], body: Data()))

        await #expect(throws: TriageError.unexpectedResponse) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test("A 429 without a delay is still a rate limit")
    func rateLimitedWithoutDelay() async {
        let api = makeAPI(HTTPResponse(status: 429, headers: ["Retry-After": "soon"], body: Data()))

        await #expect(throws: TriageError.rateLimited(retryAfterSeconds: nil)) {
            try await api.ticket(id: 1, token: token)
        }
    }

    @Test("Header names are compared without case")
    func headerCase() {
        let response = HTTPResponse(status: 429, headers: ["Retry-After": "30"], body: Data())

        #expect(response.headers["retry-after"] == "30")
    }

    @Test("A request shows neither its token nor its body when printed or dumped")
    func requestIsRedacted() throws {
        let request = HTTPRequest(
            method: .post,
            url: baseURL.appendingPathComponent("login"),
            headers: ["Authorization": "Bearer 12|secret-value"],
            body: Data(#"{"password":"hunter2-secret"}"#.utf8)
        )
        var output = "\(request) \(String(reflecting: request))"

        dump(request, to: &output)

        #expect(!output.contains("secret"))
        #expect(output.contains("/api/v1/login"))
    }
}
