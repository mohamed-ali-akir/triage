import Foundation
import Testing

@testable import TriageApp

/// Answers what the test prepared, and counts the requests.
private final class FakeAuthenticator: OwnerAuthenticator, @unchecked Sendable {
    private let lock = NSLock()
    private let answer: Bool
    private var count = 0
    private var available: Bool

    init(answer: Bool, available: Bool = true) {
        self.answer = answer
        self.available = available
    }

    var canAuthenticate: Bool {
        get { lock.withLock { available } }
        set { lock.withLock { available = newValue } }
    }

    var requests: Int { lock.withLock { count } }

    func authenticate(reason: String) async -> Bool {
        lock.withLock { count += 1 }
        return answer
    }
}

@Suite("Face ID lock")
@MainActor
struct AppLockTests {
    private let defaults = UserDefaults(suiteName: "fr.triage.tests.\(UUID().uuidString)")!

    @Test("Disabled by default: leaving the application locks nothing")
    func disabledByDefault() {
        let lock = AppLock(defaults: defaults, authenticator: FakeAuthenticator(answer: true))

        lock.didEnterBackground()

        #expect(!lock.isEnabled)
        #expect(!lock.isLocked)
    }

    @Test("Once enabled, the setting is kept and the next launch starts locked")
    func keptSetting() {
        let lock = AppLock(defaults: defaults, authenticator: FakeAuthenticator(answer: true))
        lock.setEnabled(true)

        let next = AppLock(defaults: defaults, authenticator: FakeAuthenticator(answer: true))

        #expect(next.isEnabled)
        #expect(next.isLocked)
    }

    @Test("Coming back asks for the owner, and a success unlocks")
    func unlock() async {
        let authenticator = FakeAuthenticator(answer: true)
        let lock = AppLock(defaults: defaults, authenticator: authenticator)
        lock.setEnabled(true)
        lock.didEnterBackground()

        #expect(lock.isLocked)

        await lock.unlock(reason: "test")

        #expect(!lock.isLocked)
        #expect(authenticator.requests == 1)
    }

    @Test("A failed authentication keeps the application locked")
    func failure() async {
        let lock = AppLock(defaults: defaults, authenticator: FakeAuthenticator(answer: false))
        lock.setEnabled(true)
        lock.didEnterBackground()

        await lock.unlock(reason: "test")

        #expect(lock.isLocked)
    }

    @Test("Without a passcode on the iPhone, the lock cannot be enabled")
    func noPasscode() {
        let lock = AppLock(defaults: defaults, authenticator: FakeAuthenticator(answer: true, available: false))

        lock.setEnabled(true)

        #expect(!lock.isAvailable)
        #expect(!lock.isEnabled)
    }

    @Test("A passcode removed after enabling the lock turns it off instead of locking the technician out")
    func passcodeRemoved() async {
        let authenticator = FakeAuthenticator(answer: false)
        let lock = AppLock(defaults: defaults, authenticator: authenticator)
        lock.setEnabled(true)
        lock.didEnterBackground()
        authenticator.canAuthenticate = false

        await lock.unlock(reason: "test")

        #expect(!lock.isLocked)
        #expect(!lock.isEnabled)
        #expect(authenticator.requests == 0)
    }

    @Test("Logging in with the password unlocks without asking for Face ID")
    func loginUnlocks() {
        let authenticator = FakeAuthenticator(answer: true)
        let lock = AppLock(defaults: defaults, authenticator: authenticator)
        lock.setEnabled(true)
        lock.didEnterBackground()

        lock.didLogIn()

        #expect(!lock.isLocked)
        #expect(authenticator.requests == 0)
    }

    @Test("An unlocked application asks for nothing")
    func nothingToUnlock() async {
        let authenticator = FakeAuthenticator(answer: true)
        let lock = AppLock(defaults: defaults, authenticator: authenticator)

        await lock.unlock(reason: "test")

        #expect(authenticator.requests == 0)
    }
}

@Suite("Covers of the screens")
struct CoverTests {
    @Test("A locked session is covered by the lock, in front or not")
    func locked() {
        #expect(Cover.of(isLoggedIn: true, isLocked: true, isActive: true) == .lock)
        #expect(Cover.of(isLoggedIn: true, isLocked: true, isActive: false) == .lock)
    }

    @Test("Out of the front, the tickets are hidden, even without Face ID")
    func appSwitcher() {
        #expect(Cover.of(isLoggedIn: true, isLocked: false, isActive: false) == .privacy)
        #expect(Cover.of(isLoggedIn: false, isLocked: false, isActive: false) == .privacy)
    }

    @Test("In front and unlocked, nothing is covered; the login screen is never locked")
    func visible() {
        #expect(Cover.of(isLoggedIn: true, isLocked: false, isActive: true) == .none)
        #expect(Cover.of(isLoggedIn: false, isLocked: true, isActive: true) == .none)
    }
}

@Suite("Privacy")
struct PrivacyTests {
    @Test("The privacy manifest declares no tracking and no collected data")
    func manifest() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let data = try Data(contentsOf: url)
        let manifest = try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        #expect((manifest["NSPrivacyTrackingDomains"] as? [Any])?.isEmpty == true)
    }

    @Test("Face ID says why it is used")
    func faceIDReason() throws {
        let reason = try #require(Bundle.main.object(forInfoDictionaryKey: "NSFaceIDUsageDescription") as? String)

        #expect(!reason.isEmpty)
    }
}
