import TriageDomain

/// What a screen shows of an error. The view turns each case into a sentence of the string
/// catalogue; a message written by the server (already in French) is passed on as it is.
///
/// An expired session is not a `ScreenError`: the view models report it through their
/// `onSessionExpired` closure, and the application goes back to the login screen.
public enum ScreenError: Equatable, Sendable {
    case offline
    /// Too many requests; the delay asked by the server (`Retry-After`), when it gave one.
    case rateLimited(retryAfterSeconds: Int?)
    case forbidden(message: String)
    case notFound
    case invalid(message: String, fieldErrors: [String: [String]])
    case rejected(ValidationIssue)
    case server
    case storageUnavailable
    case unexpected

    /// A `TriageError` is translated case by case; any other error is unexpected.
    public init(_ error: any Error) {
        guard let triageError = error as? TriageError else {
            self = .unexpected
            return
        }

        switch triageError {
        case .offline:
            self = .offline
        case .rateLimited(let retryAfterSeconds):
            self = .rateLimited(retryAfterSeconds: retryAfterSeconds)
        case .forbidden(let message):
            self = .forbidden(message: message)
        case .notFound:
            self = .notFound
        case .invalid(let message, let fieldErrors):
            self = .invalid(message: message, fieldErrors: fieldErrors)
        case .rejected(let issue):
            self = .rejected(issue)
        case .server:
            self = .server
        case .storageUnavailable:
            self = .storageUnavailable
        case .sessionExpired, .unexpectedResponse:
            // The view models handle an expired session before they get here.
            self = .unexpected
        }
    }
}

extension ScreenError {
    /// The error to show, or nil when there is nothing to show: the session expired (reported
    /// through `onSessionExpired`), or the task was cancelled because the screen went away.
    @MainActor
    static func reporting(_ error: any Error, onSessionExpired: @MainActor () -> Void) -> ScreenError? {
        if error is CancellationError {
            return nil
        }

        if let triageError = error as? TriageError, triageError == .sessionExpired {
            onSessionExpired()
            return nil
        }

        return ScreenError(error)
    }
}
