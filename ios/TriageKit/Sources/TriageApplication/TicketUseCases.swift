import TriageDomain

/// The tickets assigned to the technician, most urgent first, one page at a time.
public struct ListMyTickets: Sendable {
    private let gateway: any TicketGateway
    private let keeper: SessionKeeper

    public init(gateway: any TicketGateway, keeper: SessionKeeper) {
        self.gateway = gateway
        self.keeper = keeper
    }

    /// - Parameter status: nil for every open ticket (closed tickets are left out by the server).
    public func execute(status: TicketStatusFilter?, page: Int = 1) async throws -> TicketPage {
        try await keeper.authorized { token in
            try await gateway.tickets(status: status, page: max(page, 1), token: token)
        }
    }
}

/// One ticket with its thread and the actions the server allows.
public struct ShowTicket: Sendable {
    private let gateway: any TicketGateway
    private let keeper: SessionKeeper

    public init(gateway: any TicketGateway, keeper: SessionKeeper) {
        self.gateway = gateway
        self.keeper = keeper
    }

    public func execute(id: Int) async throws -> TicketDetail {
        try await keeper.authorized { token in
            try await gateway.ticket(id: id, token: token)
        }
    }
}

/// Moves a ticket to one of the statuses the server offered.
public struct ChangeTicketStatus: Sendable {
    private let gateway: any TicketGateway
    private let keeper: SessionKeeper

    public init(gateway: any TicketGateway, keeper: SessionKeeper) {
        self.gateway = gateway
        self.keeper = keeper
    }

    public func execute(ticketID: Int, to status: TicketStatus) async throws -> TicketSummary {
        try await keeper.authorized { token in
            try await gateway.changeStatus(ticketID: ticketID, to: status.value, token: token)
        }
    }
}

/// Answers the requester, or writes an internal note that only the support staff reads.
public struct PostMessage: Sendable {
    private let gateway: any TicketGateway
    private let keeper: SessionKeeper

    public init(gateway: any TicketGateway, keeper: SessionKeeper) {
        self.gateway = gateway
        self.keeper = keeper
    }

    public func execute(ticketID: Int, body: String, isInternal: Bool) async throws -> Message {
        let text = try MessageRules.normalized(body)

        return try await keeper.authorized { token in
            try await gateway.postMessage(ticketID: ticketID, body: text, isInternal: isInternal, token: token)
        }
    }
}
