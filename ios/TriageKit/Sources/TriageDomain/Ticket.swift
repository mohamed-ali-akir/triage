import Foundation

/// A status as the server sends it: a code and the label to show.
///
/// The application never decides which status comes next: the server lists, for each ticket,
/// the statuses the technician may choose (see `TicketDetail.allowedStatuses`).
public struct TicketStatus: Hashable, Sendable {
    public let value: String
    public let label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// The statuses the list of tickets can be filtered on.
public enum TicketStatusFilter: String, CaseIterable, Sendable {
    case assigned
    case inProgress = "in_progress"
    case waitingUser = "waiting_user"
    case resolved
    case closed
}

/// A priority as the server sends it, with its level for the colour of the badge.
public struct TicketPriority: Hashable, Sendable {
    public enum Level: Sendable {
        case critical
        case high
        case normal
        case low
        case unknown
    }

    public let value: String
    public let label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }

    public var level: Level {
        switch value {
        case "critical":
            .critical
        case "high":
            .high
        case "normal":
            .normal
        case "low":
            .low
        default:
            .unknown
        }
    }
}

/// A ticket in the list: no description and no messages, they come with the detail.
public struct TicketSummary: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let status: TicketStatus
    public let priority: TicketPriority?
    public let category: TicketCategory?
    public let requester: Person
    public let assignee: Person?
    public let isLate: Bool
    public let resolveDeadline: Date?
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: Int,
        title: String,
        status: TicketStatus,
        priority: TicketPriority?,
        category: TicketCategory?,
        requester: Person,
        assignee: Person?,
        isLate: Bool,
        resolveDeadline: Date?,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.priority = priority
        self.category = category
        self.requester = requester
        self.assignee = assignee
        self.isLate = isLate
        self.resolveDeadline = resolveDeadline
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// One message of the thread. An internal note is never shown to the requester.
public struct Message: Identifiable, Hashable, Sendable {
    public let id: Int
    public let body: String
    public let isInternal: Bool
    public let author: Person
    public let createdAt: Date

    public init(id: Int, body: String, isInternal: Bool, author: Person, createdAt: Date) {
        self.id = id
        self.body = body
        self.isInternal = isInternal
        self.author = author
        self.createdAt = createdAt
    }
}

/// A ticket opened by the technician: the summary, the description, the thread, and what the
/// server allows this technician to do with it.
public struct TicketDetail: Identifiable, Hashable, Sendable {
    public let summary: TicketSummary
    public let description: String
    /// The latest messages of the thread, from the oldest to the newest.
    public let messages: [Message]
    /// The older messages the server left out of `messages` (they are read on the website).
    public let earlierMessagesCount: Int
    public let allowedStatuses: [TicketStatus]
    public let canReply: Bool

    public var id: Int { summary.id }

    public init(
        summary: TicketSummary,
        description: String,
        messages: [Message],
        earlierMessagesCount: Int,
        allowedStatuses: [TicketStatus],
        canReply: Bool
    ) {
        self.summary = summary
        self.description = description
        self.messages = messages
        self.earlierMessagesCount = earlierMessagesCount
        self.allowedStatuses = allowedStatuses
        self.canReply = canReply
    }
}

/// One page of the list of assigned tickets.
public struct TicketPage: Hashable, Sendable {
    public let tickets: [TicketSummary]
    public let currentPage: Int
    public let lastPage: Int
    public let total: Int

    public init(tickets: [TicketSummary], currentPage: Int, lastPage: Int, total: Int) {
        self.tickets = tickets
        self.currentPage = currentPage
        self.lastPage = lastPage
        self.total = total
    }

    public var hasNextPage: Bool { currentPage < lastPage }
}
