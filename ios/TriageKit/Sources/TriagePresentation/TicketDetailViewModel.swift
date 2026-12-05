import Observation
import TriageApplication
import TriageDomain

/// One ticket: its thread, the statuses the server allows, and the message being written.
@MainActor
@Observable
public final class TicketDetailViewModel {
    public enum Phase: Equatable, Sendable {
        case loading
        case loaded(TicketDetail)
        case failed(ScreenError)
    }

    public let ticketID: Int
    public private(set) var phase: Phase = .loading

    public var draft = "" {
        didSet { actionError = nil }
    }

    /// True for an internal note, that only the support staff reads.
    public var isInternal = false
    public private(set) var isSending = false
    public private(set) var isChangingStatus = false
    /// The error of an action (status change, message): the ticket stays on screen.
    public private(set) var actionError: ScreenError?

    /// Increased by every load: only the answer to the latest request is shown.
    @ObservationIgnored private var generation = 0

    private let showTicket: ShowTicket
    private let changeTicketStatus: ChangeTicketStatus
    private let postMessage: PostMessage
    private let onSessionExpired: @MainActor () -> Void

    public init(
        ticketID: Int,
        showTicket: ShowTicket,
        changeTicketStatus: ChangeTicketStatus,
        postMessage: PostMessage,
        onSessionExpired: @escaping @MainActor () -> Void
    ) {
        self.ticketID = ticketID
        self.showTicket = showTicket
        self.changeTicketStatus = changeTicketStatus
        self.postMessage = postMessage
        self.onSessionExpired = onSessionExpired
    }

    /// The ticket on screen, once loaded.
    public var detail: TicketDetail? {
        if case .loaded(let detail) = phase {
            return detail
        }

        return nil
    }

    /// The server says whether this technician may write in the thread (a closed ticket refuses).
    public var canReply: Bool { detail?.canReply ?? false }

    /// An internal note follows the same permission as an answer.
    public var canWriteInternalNote: Bool { canReply }

    /// A status change or a message is under way: only one action at a time, like on Android.
    public var isWorking: Bool { isSending || isChangingStatus }

    /// The send button is active once the draft holds something other than spaces; a draft too
    /// short or too long is still sent to `send()`, which explains the rule that it breaks.
    public var canSend: Bool {
        canReply && !isWorking && !draft.allSatisfy(\.isWhitespace)
    }

    /// Loads the ticket. A ticket already on screen stays there while it is loaded again.
    public func load() async {
        generation += 1
        let request = generation

        if detail == nil {
            phase = .loading
        }

        do {
            let loaded = try await showTicket.execute(id: ticketID)

            guard request == generation else {
                return
            }

            phase = .loaded(loaded)
            actionError = nil
        } catch {
            guard request == generation, let shown = report(error) else {
                return
            }

            if detail == nil {
                phase = .failed(shown)
            } else {
                actionError = shown
            }
        }
    }

    /// Moves the ticket to one of the statuses the server offered, then loads it again: the
    /// statuses allowed next depend on the new one.
    public func changeStatus(to status: TicketStatus) async {
        guard !isWorking else {
            return
        }

        isChangingStatus = true
        actionError = nil
        defer { isChangingStatus = false }

        let updated: TicketSummary
        do {
            updated = try await changeTicketStatus.execute(ticketID: ticketID, to: status)
        } catch {
            actionError = report(error)
            return
        }

        // The new status is shown at once, with no next status until the reload brings them: if
        // the reload fails, the screen does not offer a transition from the old status.
        if let shown = detail {
            phase = .loaded(
                TicketDetail(
                    summary: updated,
                    description: shown.description,
                    messages: shown.messages,
                    earlierMessagesCount: shown.earlierMessagesCount,
                    allowedStatuses: [],
                    canReply: shown.canReply
                )
            )
        }

        await load()
    }

    /// Sends the draft as an answer or as an internal note. The draft is only emptied once the
    /// server accepted it.
    public func send() async {
        guard !isWorking, canReply else {
            return
        }

        isSending = true
        actionError = nil
        defer { isSending = false }

        let sent = draft
        let message: Message
        do {
            message = try await postMessage.execute(ticketID: ticketID, body: sent, isInternal: isInternal)
        } catch {
            actionError = report(error)
            return
        }

        // What the technician typed during the request is kept.
        if draft == sent {
            draft = ""
        }
        isInternal = false

        // The message is in the thread at once, even if the reload fails: it is not sent twice.
        if let shown = detail, !shown.messages.contains(where: { $0.id == message.id }) {
            phase = .loaded(
                TicketDetail(
                    summary: shown.summary,
                    description: shown.description,
                    messages: shown.messages + [message],
                    earlierMessagesCount: shown.earlierMessagesCount,
                    allowedStatuses: shown.allowedStatuses,
                    canReply: shown.canReply
                )
            )
        }

        await load()
    }

    private func report(_ error: any Error) -> ScreenError? {
        ScreenError.reporting(error, onSessionExpired: onSessionExpired)
    }
}
