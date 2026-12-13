import Testing
import TriageApplication
import TriageDomain
import TriageTestSupport

/// A ticket gateway and a store holding a valid session, as each use case needs them.
private struct Context {
    let gateway = FakeTicketGateway()
    let store: InMemoryCredentialStore
    let keeper: SessionKeeper

    init(session: Session? = Samples.session()) {
        store = InMemoryCredentialStore(session: session)
        keeper = SessionKeeper(store: store, now: { Samples.now })
    }

    var token: AccessToken { Samples.session().token }
}

@Suite("List my tickets")
struct ListMyTicketsTests {
    @Test("The page asked for is fetched with the token of the session")
    func fetchesThePage() async throws {
        let context = Context()
        await context.gateway.willReturnTickets(.success(Samples.page([Samples.ticket()], currentPage: 2, lastPage: 3)))

        let page = try await ListMyTickets(gateway: context.gateway, keeper: context.keeper)
            .execute(status: .resolved, page: 2)

        #expect(page.tickets == [Samples.ticket()])
        #expect(page.hasNextPage)
        #expect(await context.gateway.calls == [.tickets(status: .resolved, page: 2, token: context.token)])
    }

    @Test("A page number below one asks for the first page")
    func firstPage() async throws {
        let context = Context()
        await context.gateway.willReturnTickets(.success(Samples.page([])))

        _ = try await ListMyTickets(gateway: context.gateway, keeper: context.keeper).execute(status: nil, page: 0)

        #expect(await context.gateway.calls == [.tickets(status: nil, page: 1, token: context.token)])
    }

    @Test("When the server refuses the token, the session is forgotten")
    func revokedToken() async {
        let context = Context()
        await context.gateway.willReturnTickets(.failure(.sessionExpired))

        await #expect(throws: TriageError.sessionExpired) {
            try await ListMyTickets(gateway: context.gateway, keeper: context.keeper).execute(status: nil)
        }

        #expect(context.store.stored == nil)
    }

    @Test("Without a valid session, no request is sent", arguments: [nil, Samples.session(expiresAt: Samples.now)])
    func noValidSession(session: Session?) async {
        let context = Context(session: session)

        await #expect(throws: TriageError.sessionExpired) {
            try await ListMyTickets(gateway: context.gateway, keeper: context.keeper).execute(status: nil)
        }

        #expect(await context.gateway.calls.isEmpty)
    }

    @Test(
        "Other errors keep the session",
        arguments: [
            TriageError.offline,
            .rateLimited(retryAfterSeconds: 60),
            .server(status: 500),
            .forbidden(message: "Réservé aux techniciens."),
        ]
    )
    func otherErrorsKeepTheSession(error: TriageError) async {
        let context = Context()
        await context.gateway.willReturnTickets(.failure(error))

        await #expect(throws: error) {
            try await ListMyTickets(gateway: context.gateway, keeper: context.keeper).execute(status: nil)
        }

        #expect(context.store.stored == Samples.session())
    }
}

@Suite("Show a ticket")
struct ShowTicketTests {
    @Test("The detail comes with the thread and the statuses the server allows")
    func detail() async throws {
        let context = Context()
        await context.gateway.willReturnTicket(.success(Samples.detail()))

        let detail = try await ShowTicket(gateway: context.gateway, keeper: context.keeper).execute(id: 7)

        #expect(detail == Samples.detail())
        #expect(await context.gateway.calls == [.ticket(id: 7, token: context.token)])
    }

    @Test("A ticket of another technician is refused and the session is kept")
    func forbidden() async {
        let context = Context()
        let refusal = TriageError.forbidden(message: "Ce ticket n'est pas assigné à ce technicien.")
        await context.gateway.willReturnTicket(.failure(refusal))

        await #expect(throws: refusal) {
            try await ShowTicket(gateway: context.gateway, keeper: context.keeper).execute(id: 99)
        }

        #expect(context.store.stored != nil)
    }
}

@Suite("Change the status")
struct ChangeTicketStatusTests {
    @Test("The code of the chosen status is sent")
    func sendsTheCode() async throws {
        let context = Context()
        await context.gateway.willReturnStatusChange(.success(Samples.ticket()))

        _ = try await ChangeTicketStatus(gateway: context.gateway, keeper: context.keeper)
            .execute(ticketID: 7, to: Samples.resolved)

        #expect(await context.gateway.calls == [.changeStatus(ticketID: 7, status: "resolved", token: context.token)])
    }

    @Test("A transition refused by the server is passed on with its message")
    func refusedTransition() async {
        let context = Context()
        let message = "Transition interdite : « Assigné » vers « Résolu »."
        let refusal = TriageError.invalid(message: message, fieldErrors: [:])
        await context.gateway.willReturnStatusChange(.failure(refusal))

        await #expect(throws: refusal) {
            try await ChangeTicketStatus(gateway: context.gateway, keeper: context.keeper)
                .execute(ticketID: 7, to: Samples.resolved)
        }
    }
}

@Suite("Post a message")
struct PostMessageTests {
    @Test("The message is trimmed and sent as an answer or as an internal note", arguments: [false, true])
    func sendsTheMessage(isInternal: Bool) async throws {
        let context = Context()
        await context.gateway.willReturnMessage(.success(Samples.message(isInternal: isInternal)))

        _ = try await PostMessage(gateway: context.gateway, keeper: context.keeper)
            .execute(ticketID: 7, body: "  Je regarde.  ", isInternal: isInternal)

        let expected = FakeTicketGateway.Call.postMessage(
            ticketID: 7,
            body: "Je regarde.",
            isInternal: isInternal,
            token: context.token
        )
        #expect(await context.gateway.calls == [expected])
    }

    @Test(
        "A message that breaks the rules is refused without any request",
        arguments: ["a", String(repeating: "x", count: 5_001)]
    )
    func refusedLocally(body: String) async {
        let context = Context()

        await #expect(throws: TriageError.self) {
            try await PostMessage(gateway: context.gateway, keeper: context.keeper)
                .execute(ticketID: 7, body: body, isInternal: false)
        }

        #expect(await context.gateway.calls.isEmpty)
    }

    @Test("A closed ticket accepts no message: the refusal of the server is passed on")
    func closedTicket() async {
        let context = Context()
        let refusal = TriageError.forbidden(message: "Le ticket est clos.")
        await context.gateway.willReturnMessage(.failure(refusal))

        await #expect(throws: refusal) {
            try await PostMessage(gateway: context.gateway, keeper: context.keeper)
                .execute(ticketID: 7, body: "Merci.", isInternal: false)
        }
    }
}

@Suite("Session keeper")
struct SessionKeeperTests {
    @Test("A store that cannot be read is reported, and no request is sent")
    func unreadableStore() async {
        let gateway = FakeTicketGateway()
        let store = InMemoryCredentialStore(session: Samples.session(), failsOnLoad: true)
        let list = ListMyTickets(gateway: gateway, keeper: SessionKeeper(store: store, now: { Samples.now }))

        await #expect(throws: TriageError.storageUnavailable) {
            try await list.execute(status: nil, page: 1)
        }

        #expect(await gateway.calls.isEmpty)
        #expect(store.stored == Samples.session())
    }

    @Test("A late refusal of an old token does not forget the session opened since")
    func newSessionKept() async throws {
        let gateway = FakeTicketGateway()
        let store = InMemoryCredentialStore(session: Samples.session(token: "1|old"))
        let list = ListMyTickets(gateway: gateway, keeper: SessionKeeper(store: store, now: { Samples.now }))
        await gateway.willReturnTickets(.failure(.sessionExpired))
        await gateway.gate.close()

        let request = Task { try await list.execute(status: nil, page: 1) }
        while await gateway.calls.isEmpty {
            await Task.yield()
        }
        try store.save(Samples.session(token: "2|new"))
        await gateway.gate.open()

        await #expect(throws: TriageError.sessionExpired) {
            try await request.value
        }
        #expect(store.stored?.token == AccessToken("2|new"))
    }
}
