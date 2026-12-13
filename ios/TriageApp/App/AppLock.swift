import Foundation
import LocalAuthentication
import Observation

/// Asks the owner of the iPhone to prove it is them: Face ID, Touch ID, or the passcode.
protocol OwnerAuthenticator: Sendable {
    /// False when the iPhone has no passcode: nothing could then unlock the application.
    var canAuthenticate: Bool { get }

    func authenticate(reason: String) async -> Bool
}

struct LocalAuthenticator: OwnerAuthenticator {
    var canAuthenticate: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func authenticate(reason: String) async -> Bool {
        // .deviceOwnerAuthentication falls back on the passcode: a failed Face ID never locks
        // the technician out of the application.
        let context = LAContext()
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

/// The optional lock of the application: once enabled, coming back to Triage asks for Face ID.
///
/// The setting is a plain boolean in UserDefaults: it holds no personal data.
@MainActor
@Observable
final class AppLock {
    static let settingKey = "lockWithFaceID"

    private(set) var isLocked = false
    private(set) var isAuthenticating = false
    private(set) var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Self.settingKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let authenticator: any OwnerAuthenticator

    init(defaults: UserDefaults = .standard, authenticator: any OwnerAuthenticator = LocalAuthenticator()) {
        self.defaults = defaults
        self.authenticator = authenticator
        self.isEnabled = defaults.bool(forKey: Self.settingKey)
        self.isLocked = isEnabled
    }

    /// Whether the lock can be enabled: an iPhone without a passcode could never unlock it.
    var isAvailable: Bool {
        authenticator.canAuthenticate
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled && authenticator.canAuthenticate
    }

    /// The technician has just typed their password: asking for Face ID on top would be useless.
    func didLogIn() {
        isLocked = false
    }

    /// The application left the screen: it is locked until the owner comes back.
    func didEnterBackground() {
        if isEnabled {
            isLocked = true
        }
    }

    func unlock(reason: String) async {
        guard isLocked, !isAuthenticating else {
            return
        }

        // The passcode was removed since the lock was enabled: nothing could unlock the
        // application any more, so the lock is turned off rather than shutting the technician out.
        guard authenticator.canAuthenticate else {
            isEnabled = false
            isLocked = false
            return
        }

        isAuthenticating = true
        defer { isAuthenticating = false }

        if await authenticator.authenticate(reason: reason) {
            isLocked = false
        }
    }
}

/// What covers the screens of the application.
enum Cover: Equatable {
    case none
    /// The Face ID lock: the technician is logged in and has not unlocked yet.
    case lock
    /// The application is not in front: the snapshot of the app switcher must show no ticket.
    case privacy

    static func of(isLoggedIn: Bool, isLocked: Bool, isActive: Bool) -> Cover {
        if isLoggedIn && isLocked {
            return .lock
        }

        return isActive ? .none : .privacy
    }
}
