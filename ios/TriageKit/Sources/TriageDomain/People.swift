/// Someone named in a ticket. The API only ever sends the identifier and the name of other people.
public struct Person: Hashable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

/// The technician who is logged in. Only their own profile carries an e-mail address.
public struct Technician: Hashable, Sendable, Codable {
    public let id: Int
    public let name: String
    public let email: String

    public init(id: Int, name: String, email: String) {
        self.id = id
        self.name = name
        self.email = email
    }
}

/// The category of a ticket, as chosen during the triage.
public struct TicketCategory: Hashable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}
