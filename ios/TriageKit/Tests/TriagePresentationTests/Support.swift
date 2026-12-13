import TriageApplication
import TriageDomain
import TriagePresentation
import TriageTestSupport

/// Counts the calls of the `onSessionExpired` closure given to a view model.
@MainActor
final class ExpiryCounter {
    private(set) var count = 0

    func record() {
        count += 1
    }
}

/// A ticket gateway, a store holding a valid session, and the view models built on them.
@MainActor
struct TicketContext {
    let gateway = FakeTicketGateway()
    let store: InMemoryCredentialStore
    let keeper: SessionKeeper
    let expiry = ExpiryCounter()

    init(session: Session? = Samples.session()) {
        store = InMemoryCredentialStore(session: session)
        keeper = SessionKeeper(store: store, now: { Samples.now })
    }

    var token: AccessToken { Samples.session().token }

    func listModel() -> TicketListViewModel {
        let expiry = self.expiry

        return TicketListViewModel(
            listMyTickets: ListMyTickets(gateway: gateway, keeper: keeper),
            onSessionExpired: { expiry.record() }
        )
    }

    func detailModel(ticketID: Int = 7) -> TicketDetailViewModel {
        let expiry = self.expiry

        return TicketDetailViewModel(
            ticketID: ticketID,
            showTicket: ShowTicket(gateway: gateway, keeper: keeper),
            changeTicketStatus: ChangeTicketStatus(gateway: gateway, keeper: keeper),
            postMessage: PostMessage(gateway: gateway, keeper: keeper),
            onSessionExpired: { expiry.record() }
        )
    }

    /// Waits until the gateway has recorded `count` calls (a closed gate keeps them waiting).
    func waitForCalls(_ count: Int) async {
        for _ in 0..<10_000 {
            if await gateway.calls.count >= count {
                return
            }

            await Task.yield()
        }
    }
}

/// Lets the other tasks of the main actor run until `condition` holds (or gives up).
@MainActor
func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<10_000 {
        if condition() {
            return
        }

        await Task.yield()
    }
}
