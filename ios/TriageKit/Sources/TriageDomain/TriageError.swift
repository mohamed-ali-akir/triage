/// Everything that can go wrong for the technician, whatever the layer that noticed it.
///
/// The messages written by the server (in French) are kept as they are; the other cases are
/// turned into sentences by the interface.
public enum TriageError: Error, Hashable, Sendable {
    /// The token is missing, expired or revoked: the technician must log in again.
    case sessionExpired
    /// The server refuses the action for this account or this ticket (HTTP 403).
    case forbidden(message: String)
    /// The ticket does not exist (HTTP 404).
    case notFound
    /// The server refuses the data (HTTP 422), with its message and the errors of each field.
    case invalid(message: String, fieldErrors: [String: [String]])
    /// Too many requests (HTTP 429): wait before trying again.
    case rateLimited(retryAfterSeconds: Int?)
    /// The server failed (HTTP 5xx).
    case server(status: Int)
    /// No network, or no answer in time.
    case offline
    /// The answer of the server could not be understood.
    case unexpectedResponse
    /// The session could not be stored on the device.
    case storageUnavailable
    /// Refused by the application itself, before any request.
    case rejected(ValidationIssue)

    /// True when the server asks for the code of the two-factor authentication.
    public var asksForTwoFactorCode: Bool {
        if case .invalid(_, let fieldErrors) = self {
            return fieldErrors["code"] != nil
        }

        return false
    }
}

/// A rule checked by the application before sending anything.
public enum ValidationIssue: Hashable, Sendable {
    case emailRequired
    case passwordRequired
    case messageTooShort(minimum: Int)
    case messageTooLong(maximum: Int)
}
