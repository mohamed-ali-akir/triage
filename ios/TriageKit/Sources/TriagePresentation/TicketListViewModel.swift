import Observation
import TriageApplication
import TriageDomain

/// The tickets assigned to the technician, one page at a time, optionally filtered on a status.
@MainActor
@Observable
public final class TicketListViewModel {
    public enum Phase: Equatable, Sendable {
        case loading
        case loaded
        case empty
        case failed(ScreenError)
    }

    public private(set) var filter: TicketStatusFilter?
    public private(set) var phase: Phase = .loading
    public private(set) var tickets: [TicketSummary] = []
    public private(set) var isLoadingNextPage = false
    public private(set) var canLoadMore = false
    /// An error that does not replace the list on screen: the next page, or a refresh, failed.
    public private(set) var actionError: ScreenError?

    @ObservationIgnored private var currentPage = 0
    /// Increased by every load of the first page: an answer to an older request is dropped, so
    /// that a page of the previous filter is never added to the new list.
    @ObservationIgnored private var generation = 0

    private let listMyTickets: ListMyTickets
    private let onSessionExpired: @MainActor () -> Void

    public init(
        listMyTickets: ListMyTickets,
        filter: TicketStatusFilter? = nil,
        onSessionExpired: @escaping @MainActor () -> Void
    ) {
        self.listMyTickets = listMyTickets
        self.filter = filter
        self.onSessionExpired = onSessionExpired
    }

    /// Loads the first page and replaces the list.
    public func load() async {
        await loadFirstPage(keepingList: false)
    }

    /// Like `load()`, but a list already on screen stays there while the request is under way.
    public func refresh() async {
        await loadFirstPage(keepingList: phase == .loaded || phase == .empty)
    }

    /// Shows the tickets of another status: the list of the previous filter is emptied at once.
    public func select(filter: TicketStatusFilter?) async {
        self.filter = filter
        tickets = []
        canLoadMore = false
        await load()
    }

    /// Loads the next page when `ticket` is the last one shown and another page follows.
    public func loadMoreIfNeeded(after ticket: TicketSummary) async {
        guard phase == .loaded, canLoadMore, !isLoadingNextPage, ticket.id == tickets.last?.id else {
            return
        }

        let request = generation
        isLoadingNextPage = true
        actionError = nil

        do {
            let page = try await listMyTickets.execute(status: filter, page: currentPage + 1)

            guard request == generation else {
                return
            }

            // A ticket can move from one page to the next between two calls (the list is sorted by
            // urgency): it is kept once.
            let known = Set(tickets.map(\.id))
            tickets += page.tickets.filter { !known.contains($0.id) }
            currentPage = page.currentPage
            canLoadMore = page.hasNextPage
            isLoadingNextPage = false
        } catch {
            guard request == generation else {
                return
            }

            isLoadingNextPage = false
            actionError = report(error)
        }
    }

    private func loadFirstPage(keepingList: Bool) async {
        generation += 1
        let request = generation
        isLoadingNextPage = false
        actionError = nil

        if !keepingList {
            phase = .loading
        }

        do {
            let page = try await listMyTickets.execute(status: filter, page: 1)

            guard request == generation else {
                return
            }

            tickets = page.tickets
            currentPage = page.currentPage
            canLoadMore = page.hasNextPage
            phase = page.tickets.isEmpty ? .empty : .loaded
        } catch {
            guard request == generation, let shown = report(error) else {
                return
            }

            if keepingList {
                actionError = shown
            } else {
                tickets = []
                canLoadMore = false
                phase = .failed(shown)
            }
        }
    }

    private func report(_ error: any Error) -> ScreenError? {
        ScreenError.reporting(error, onSessionExpired: onSessionExpired)
    }
}
