import Testing
import TriageApplication
import TriageDomain
import TriagePresentation
import TriageTestSupport

@Suite("Ticket list")
@MainActor
struct TicketListViewModelTests {
    @Test("The list is loading, then shows the first page")
    func loads() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.success(Samples.page(Samples.tickets(1...2), lastPage: 3)))
        let model = context.listModel()

        #expect(model.phase == .loading)

        await model.load()

        #expect(model.phase == .loaded)
        #expect(model.tickets == Samples.tickets(1...2))
        #expect(model.canLoadMore)
        #expect(await context.gateway.calls == [.tickets(status: nil, page: 1, token: context.token)])
    }

    @Test("No ticket gives the empty state")
    func empty() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.success(Samples.page([])))
        let model = context.listModel()

        await model.load()

        #expect(model.phase == .empty)
        #expect(model.tickets.isEmpty)
        #expect(!model.canLoadMore)
    }

    @Test(
        "An error replaces the list",
        arguments: [
            TriageError.offline,
            .server(status: 503),
            .forbidden(message: "Réservé aux techniciens."),
            .rateLimited(retryAfterSeconds: 60),
        ]
    )
    func failure(error: TriageError) async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.failure(error))
        let model = context.listModel()

        await model.load()

        #expect(model.phase == .failed(ScreenError(error)))
        #expect(model.tickets.isEmpty)
        #expect(context.expiry.count == 0)
    }

    @Test("An expired session is reported, not shown as an error")
    func sessionExpired() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.failure(.sessionExpired))
        let model = context.listModel()

        await model.load()

        #expect(context.expiry.count == 1)
        #expect(model.phase == .loading)
        #expect(context.store.stored == nil)
    }

    @Test("Without a session, the expiry is reported without any request")
    func noSession() async {
        let context = TicketContext(session: nil)
        let model = context.listModel()

        await model.load()

        #expect(context.expiry.count == 1)
        #expect(await context.gateway.calls.isEmpty)
    }

    @Test("A filter asks the server for that status only")
    func filter() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.success(Samples.page([Samples.ticket()])))
        let model = context.listModel()

        await model.select(filter: .resolved)

        #expect(model.filter == .resolved)
        #expect(model.phase == .loaded)
        #expect(await context.gateway.calls == [.tickets(status: .resolved, page: 1, token: context.token)])
    }

    @Test("Reaching the last ticket adds the next page at the end of the list")
    func nextPage() async throws {
        let context = TicketContext()
        await context.gateway.willReturnTickets(
            .success(Samples.page(Samples.tickets(1...2), currentPage: 1, lastPage: 2)),
            .success(Samples.page(Samples.tickets(3...4), currentPage: 2, lastPage: 2))
        )
        let model = context.listModel()
        await model.load()

        let lastShown = try #require(model.tickets.last)
        await model.loadMoreIfNeeded(after: lastShown)

        #expect(model.tickets == Samples.tickets(1...4))
        #expect(!model.canLoadMore)
        #expect(!model.isLoadingNextPage)
        #expect(
            await context.gateway.calls == [
                .tickets(status: nil, page: 1, token: context.token),
                .tickets(status: nil, page: 2, token: context.token),
            ]
        )

        let newLast = try #require(model.tickets.last)
        await model.loadMoreIfNeeded(after: newLast)

        #expect(await context.gateway.calls.count == 2)
    }

    @Test("A ticket that is not the last one shown loads nothing")
    func notTheLastTicket() async throws {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.success(Samples.page(Samples.tickets(1...2), lastPage: 2)))
        let model = context.listModel()
        await model.load()

        let firstShown = try #require(model.tickets.first)
        await model.loadMoreIfNeeded(after: firstShown)

        #expect(await context.gateway.calls.count == 1)
    }

    @Test("A ticket that moved to the next page is shown once")
    func noDuplicate() async throws {
        let context = TicketContext()
        await context.gateway.willReturnTickets(
            .success(Samples.page(Samples.tickets(1...2), currentPage: 1, lastPage: 2)),
            .success(Samples.page(Samples.tickets(2...3), currentPage: 2, lastPage: 2))
        )
        let model = context.listModel()
        await model.load()

        let lastShown = try #require(model.tickets.last)
        await model.loadMoreIfNeeded(after: lastShown)

        #expect(model.tickets.map(\.id) == [1, 2, 3])
    }

    @Test("The next page is never loaded twice at the same time")
    func noDoubleLoad() async throws {
        let context = TicketContext()
        await context.gateway.willReturnTickets(
            .success(Samples.page(Samples.tickets(1...2), currentPage: 1, lastPage: 3)),
            .success(Samples.page(Samples.tickets(3...4), currentPage: 2, lastPage: 3))
        )
        let model = context.listModel()
        await model.load()
        let last = try #require(model.tickets.last)
        await context.gateway.gate.close()

        let first = Task { await model.loadMoreIfNeeded(after: last) }
        await waitUntil { model.isLoadingNextPage }
        await model.loadMoreIfNeeded(after: last)
        await context.gateway.gate.open()
        await first.value

        #expect(model.tickets == Samples.tickets(1...4))
        #expect(model.canLoadMore)
        #expect(await context.gateway.calls.count == 2)
    }

    @Test("An error on the next page keeps the list")
    func nextPageFailure() async throws {
        let context = TicketContext()
        await context.gateway.willReturnTickets(
            .success(Samples.page(Samples.tickets(1...2), currentPage: 1, lastPage: 2)),
            .failure(.offline)
        )
        let model = context.listModel()
        await model.load()

        let lastShown = try #require(model.tickets.last)
        await model.loadMoreIfNeeded(after: lastShown)

        #expect(model.phase == .loaded)
        #expect(model.tickets == Samples.tickets(1...2))
        #expect(model.actionError == .offline)
        #expect(!model.isLoadingNextPage)
        #expect(model.canLoadMore)
    }

    @Test("A refresh keeps the list on screen until the new one arrives")
    func refresh() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(
            .success(Samples.page(Samples.tickets(1...2))),
            .success(Samples.page(Samples.tickets(5...5)))
        )
        let model = context.listModel()
        await model.load()
        await context.gateway.gate.close()

        let refreshing = Task { await model.refresh() }
        await context.waitForCalls(2)

        #expect(model.phase == .loaded)
        #expect(model.tickets == Samples.tickets(1...2))

        await context.gateway.gate.open()
        await refreshing.value

        #expect(model.phase == .loaded)
        #expect(model.tickets == Samples.tickets(5...5))
    }

    @Test("A failed refresh keeps the list and shows the error beside it")
    func refreshFailure() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.success(Samples.page(Samples.tickets(1...2))), .failure(.offline))
        let model = context.listModel()
        await model.load()

        await model.refresh()

        #expect(model.phase == .loaded)
        #expect(model.tickets == Samples.tickets(1...2))
        #expect(model.actionError == .offline)
    }

    @Test("The answer to an older request is dropped")
    func staleAnswer() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(
            .success(Samples.page(Samples.tickets(1...2))),
            .success(Samples.page(Samples.tickets(5...5)))
        )
        let model = context.listModel()
        await context.gateway.gate.close()

        let first = Task { await model.load() }
        await context.waitForCalls(1)
        let second = Task { await model.select(filter: .resolved) }
        await context.waitForCalls(2)
        await context.gateway.gate.open()
        await first.value
        await second.value

        #expect(model.tickets == Samples.tickets(5...5))
        #expect(model.filter == .resolved)
    }

    @Test("Another filter empties the list of the previous one at once")
    func filterEmptiesTheList() async {
        let context = TicketContext()
        await context.gateway.willReturnTickets(.success(Samples.page(Samples.tickets(1...2), lastPage: 2)))
        let model = context.listModel()
        await model.load()
        await context.gateway.gate.close()

        let change = Task { await model.select(filter: .closed) }
        await context.waitForCalls(2)

        #expect(model.phase == .loading)
        #expect(model.tickets.isEmpty)
        #expect(!model.canLoadMore)

        await context.gateway.gate.open()
        await change.value
    }
}
