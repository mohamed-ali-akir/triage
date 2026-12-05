import Foundation
import TriageDomain

/// Realistic values for the tests, close to the demonstration data of the server.
public enum Samples {
    public static let technician = Technician(id: 2, name: "Thomas Bernard", email: "tech1@triage.test")
    public static let requester = Person(id: 5, name: "Karim Benali")
    public static let inProgress = TicketStatus(value: "in_progress", label: "En cours")
    public static let resolved = TicketStatus(value: "resolved", label: "Résolu")
    public static let waitingUser = TicketStatus(value: "waiting_user", label: "En attente utilisateur")
    public static let high = TicketPriority(value: "high", label: "Haute")

    /// A fixed instant: 23 November 2026, 10:00 UTC.
    public static let now = Date(timeIntervalSince1970: 1_795_428_000)

    /// A session that expires seven days after `now`, unless told otherwise.
    public static func session(token: String = "1|sample-token", expiresAt: Date? = nil) -> Session {
        Session(
            token: AccessToken(token),
            expiresAt: expiresAt ?? now.addingTimeInterval(7 * 86_400),
            technician: technician
        )
    }

    public static func ticket(id: Int = 7, title: String = "VPN impossible depuis mon domicile") -> TicketSummary {
        TicketSummary(
            id: id,
            title: title,
            status: inProgress,
            priority: high,
            category: TicketCategory(id: 2, name: "Réseau"),
            requester: requester,
            assignee: Person(id: technician.id, name: technician.name),
            isLate: true,
            resolveDeadline: now.addingTimeInterval(4 * 3_600),
            createdAt: now.addingTimeInterval(-3_600),
            updatedAt: now
        )
    }

    public static func message(id: Int = 15, body: String = "Je regarde.", isInternal: Bool = false) -> Message {
        Message(
            id: id,
            body: body,
            isInternal: isInternal,
            author: Person(id: technician.id, name: technician.name),
            createdAt: now
        )
    }

    /// Tickets numbered after the given identifiers, to fill a page.
    public static func tickets(_ ids: ClosedRange<Int>) -> [TicketSummary] {
        ids.map { ticket(id: $0, title: "Ticket \($0)") }
    }

    public static func detail(
        id: Int = 7,
        allowedStatuses: [TicketStatus] = [waitingUser, resolved],
        canReply: Bool = true,
        earlierMessagesCount: Int = 0
    ) -> TicketDetail {
        TicketDetail(
            summary: ticket(id: id),
            description: "Le client VPN affiche « Échec de l'authentification ».",
            messages: [message(), message(id: 16, body: "Certificat expiré.", isInternal: true)],
            earlierMessagesCount: earlierMessagesCount,
            allowedStatuses: allowedStatuses,
            canReply: canReply
        )
    }

    public static func page(_ tickets: [TicketSummary], currentPage: Int = 1, lastPage: Int = 1) -> TicketPage {
        TicketPage(tickets: tickets, currentPage: currentPage, lastPage: lastPage, total: tickets.count)
    }
}
