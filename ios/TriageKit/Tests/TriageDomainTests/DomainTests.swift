import Foundation
import Testing
import TriageDomain

@Suite("Session and credentials")
struct SessionTests {
    private let technician = Technician(id: 2, name: "Thomas Bernard", email: "tech1@triage.test")

    @Test("The value of a token never appears when it is printed")
    func tokenIsRedacted() {
        let token = AccessToken("12|secret-value")

        #expect(!"\(token)".contains("secret"))
        #expect(!String(reflecting: token).contains("secret"))
        #expect(token.rawValue == "12|secret-value")
    }

    @Test("Neither the token nor the password appear in a dump")
    func dumpIsRedacted() {
        let session = Session(
            token: AccessToken("12|secret-value"),
            expiresAt: Date(timeIntervalSince1970: 0),
            technician: Technician(id: 1, name: "Thomas", email: "t@triage.test")
        )
        let credentials = Credentials(email: "a@b.fr", password: "hunter2-secret", code: "123456", deviceName: "iPhone")
        var output = ""

        dump(session, to: &output)
        dump(credentials, to: &output)

        #expect(!output.contains("secret"))
        #expect(!output.contains("123456"))
        #expect(output.contains("a@b.fr"))
    }

    @Test("The password and the code never appear when credentials are printed")
    func credentialsAreRedacted() {
        let credentials = Credentials(email: "a@b.fr", password: "hunter2-secret", code: "123456", deviceName: "iPhone")

        #expect(!"\(credentials)".contains("hunter2"))
        #expect(!"\(credentials)".contains("123456"))
    }

    @Test("A session is expired from its expiry date on")
    func expiry() {
        let expiry = Date(timeIntervalSince1970: 1_000)
        let session = Session(token: AccessToken("t"), expiresAt: expiry, technician: technician)

        #expect(!session.isExpired(at: expiry.addingTimeInterval(-1)))
        #expect(session.isExpired(at: expiry))
    }

    @Test("A session survives a round trip through JSON, as the Keychain stores it")
    func sessionIsCodable() throws {
        let expiry = Date(timeIntervalSince1970: 5_000)
        let session = Session(token: AccessToken("1|abc"), expiresAt: expiry, technician: technician)

        let decoded = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session))

        #expect(decoded == session)
    }
}

@Suite("Tickets")
struct TicketTests {
    @Test(
        "The level of a priority follows its code",
        arguments: [
            ("critical", TicketPriority.Level.critical),
            ("high", .high),
            ("normal", .normal),
            ("low", .low),
            ("someday", .unknown),
        ]
    )
    func priorityLevel(value: String, level: TicketPriority.Level) {
        #expect(TicketPriority(value: value, label: "").level == level)
    }

    @Test("A page knows whether another one follows")
    func nextPage() {
        #expect(TicketPage(tickets: [], currentPage: 1, lastPage: 2, total: 25).hasNextPage)
        #expect(!TicketPage(tickets: [], currentPage: 2, lastPage: 2, total: 25).hasNextPage)
        #expect(!TicketPage(tickets: [], currentPage: 1, lastPage: 1, total: 0).hasNextPage)
    }

    @Test("The filters use the codes of the API")
    func filterCodes() {
        #expect(
            TicketStatusFilter.allCases.map(\.rawValue) == [
                "assigned", "in_progress", "waiting_user", "resolved", "closed",
            ]
        )
    }
}

@Suite("Errors")
struct ErrorTests {
    @Test("A validation error on the code field asks for the two-factor code")
    func twoFactorRequest() {
        let askingForCode = TriageError.invalid(message: "Code requis.", fieldErrors: ["code": ["Code requis."]])
        let wrongPassword = TriageError.invalid(message: "Refusé.", fieldErrors: ["email": ["Refusé."]])

        #expect(askingForCode.asksForTwoFactorCode)
        #expect(!wrongPassword.asksForTwoFactorCode)
        #expect(!TriageError.sessionExpired.asksForTwoFactorCode)
    }
}

@Suite("Message rules")
struct MessageRulesTests {
    @Test("A message is trimmed like the server trims it")
    func trimming() throws {
        #expect(try MessageRules.normalized("  Bonjour  \n") == "Bonjour")
    }

    @Test("A message shorter than two characters is refused", arguments: ["", " ", "a", "  a \n"])
    func tooShort(body: String) {
        #expect(throws: TriageError.rejected(.messageTooShort(minimum: 2))) {
            try MessageRules.normalized(body)
        }
    }

    @Test("A message longer than 5 000 characters is refused, and 5 000 are accepted")
    func tooLong() throws {
        #expect(try MessageRules.normalized(String(repeating: "a", count: 5_000)).count == 5_000)

        #expect(throws: TriageError.rejected(.messageTooLong(maximum: 5_000))) {
            try MessageRules.normalized(String(repeating: "a", count: 5_001))
        }
    }

    @Test("The length is counted in code points, like PHP: an emoji with a skin tone counts as two")
    func codePoints() throws {
        #expect(try MessageRules.normalized("👍🏽") == "👍🏽")
    }
}
