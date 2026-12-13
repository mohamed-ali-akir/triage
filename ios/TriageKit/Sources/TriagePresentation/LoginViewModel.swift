import Observation
import TriageApplication
import TriageDomain

/// The login screen: the address, the password, and the code of the two-factor authentication
/// once the server asks for it.
@MainActor
@Observable
public final class LoginViewModel {
    public var email = "" {
        didSet { error = nil }
    }

    public var password = "" {
        didSet { error = nil }
    }

    public var code = "" {
        didSet { error = nil }
    }

    /// Becomes true when the server asks for the code, and stays true.
    public private(set) var needsCode = false
    public private(set) var isSubmitting = false
    public private(set) var error: ScreenError?

    private let logIn: LogIn
    private let deviceName: String

    public init(logIn: LogIn, deviceName: String) {
        self.logIn = logIn
        self.deviceName = deviceName
    }

    /// Logs in with the fields as they are. Returns the session on success, nil otherwise or when
    /// a submission is already under way. After a success, the password and the code are wiped.
    public func submit() async -> Session? {
        guard !isSubmitting else {
            return nil
        }

        isSubmitting = true
        error = nil
        defer { isSubmitting = false }

        do {
            let session = try await logIn.execute(
                email: email,
                password: password,
                code: code,
                deviceName: deviceName
            )
            password = ""
            code = ""
            return session
        } catch {
            if let triageError = error as? TriageError, triageError.asksForTwoFactorCode {
                needsCode = true
            }

            // Logging in never meets an expired session: there is none yet.
            self.error = ScreenError.reporting(error, onSessionExpired: {})
            return nil
        }
    }
}
