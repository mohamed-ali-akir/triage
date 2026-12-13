import Observation
import TriageApplication
import TriageDomain

/// The session of the application: the root view shows the login screen or the tickets from it.
@MainActor
@Observable
public final class SessionModel {
    public private(set) var session: Session?
    /// True when the session ended without the technician asking: the login screen says so.
    public private(set) var didExpire = false

    private let restoreSession: RestoreSession
    private let logOutUseCase: LogOut

    public init(restoreSession: RestoreSession, logOut: LogOut) {
        self.restoreSession = restoreSession
        self.logOutUseCase = logOut
    }

    public var isLoggedIn: Bool { session != nil }

    /// Finds the session kept by a previous launch, if it is still valid.
    public func restore() {
        session = restoreSession.execute()
    }

    public func didLogIn(_ session: Session) {
        self.session = session
        didExpire = false
    }

    /// The session is forgotten on the screen at once; the use case clears the device, then
    /// revokes the token on the server.
    public func logOut() async {
        session = nil
        didExpire = false
        await logOutUseCase.execute()
    }

    /// Called by a screen whose request was refused for want of a valid session. A late answer
    /// after a logout does not show the expiry.
    public func sessionDidExpire() {
        guard session != nil else {
            return
        }

        session = nil
        didExpire = true
    }

    /// Like `sessionDidExpire()`, for the screens of the session that holds `token`: a refusal of
    /// an old token, arriving after a new login, does not end the new session.
    public func sessionDidExpire(for token: AccessToken) {
        guard session?.token == token else {
            return
        }

        sessionDidExpire()
    }
}
