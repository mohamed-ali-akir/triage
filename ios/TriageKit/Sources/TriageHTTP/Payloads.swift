import Foundation
import TriageDomain

// The JSON exchanged with the API (docs/API.md). Keys are decoded from snake_case; these types
// stay internal and are turned into domain values at once.

struct LoginPayload: Encodable {
    let email: String
    let password: String
    let deviceName: String
    let code: String?
}

struct StatusPayload: Encodable {
    let status: String
}

struct MessagePayload: Encodable {
    let body: String
    let isInternal: Bool
}

struct DataEnvelope<Wrapped: Decodable>: Decodable {
    let data: Wrapped
}

struct LoginResponse: Decodable {
    let token: String
    let expiresAt: Date
    let user: TechnicianDTO
}

struct TechnicianDTO: Decodable {
    let id: Int
    let name: String
    let email: String

    var technician: Technician { Technician(id: id, name: name, email: email) }
}

struct PersonDTO: Decodable {
    let id: Int
    let name: String

    var person: Person { Person(id: id, name: name) }
}

struct LabelledValueDTO: Decodable {
    let value: String
    let label: String
}

struct CategoryDTO: Decodable {
    let id: Int
    let name: String
}

struct TicketDTO: Decodable {
    let id: Int
    let title: String
    let status: LabelledValueDTO
    let priority: LabelledValueDTO?
    let category: CategoryDTO?
    let requester: PersonDTO
    let assignee: PersonDTO?
    let isLate: Bool
    let resolveDeadline: Date?
    let createdAt: Date
    let updatedAt: Date

    var summary: TicketSummary {
        TicketSummary(
            id: id,
            title: title,
            status: TicketStatus(value: status.value, label: status.label),
            priority: priority.map { TicketPriority(value: $0.value, label: $0.label) },
            category: category.map { TicketCategory(id: $0.id, name: $0.name) },
            requester: requester.person,
            assignee: assignee?.person,
            isLate: isLate,
            resolveDeadline: resolveDeadline,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

struct TicketDetailDTO: Decodable {
    let description: String
    let messages: [MessageDTO]
    let earlierMessagesCount: Int
    let allowedStatuses: [LabelledValueDTO]
    let canReply: Bool

    func detail(of summary: TicketSummary) -> TicketDetail {
        TicketDetail(
            summary: summary,
            description: description,
            messages: messages.map(\.message),
            earlierMessagesCount: earlierMessagesCount,
            allowedStatuses: allowedStatuses.map { TicketStatus(value: $0.value, label: $0.label) },
            canReply: canReply
        )
    }
}

struct MessageDTO: Decodable {
    let id: Int
    let body: String
    let isInternal: Bool
    let author: PersonDTO
    let createdAt: Date

    var message: Message {
        Message(id: id, body: body, isInternal: isInternal, author: author.person, createdAt: createdAt)
    }
}

struct TicketPageDTO: Decodable {
    struct Meta: Decodable {
        let currentPage: Int
        let lastPage: Int
        let total: Int
    }

    let data: [TicketDTO]
    let meta: Meta
}

/// The body of every error answer of Laravel: a message, and for a 422 the errors of each field.
struct ErrorBody: Decodable {
    let message: String?
    let errors: [String: [String]]?
}
