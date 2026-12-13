import Testing
import TriageApplication
import TriageDomain
import TriageTestSupport

@Suite("Log in")
struct LogInTests {
    private let store = InMemoryCredentialStore()

    @Test("A successful login keeps the session on the device")
    func keepsTheSession() async throws {
        let gateway = FakeAuthGateway(logInResults: [.success(Samples.session())])
        let logIn = LogIn(gateway: gateway, store: store)

        let session = try await logIn.execute(
            email: "tech1@triage.test",
            password: "secret",
            code: nil,
            deviceName: "iPhone"
        )

        #expect(session == Samples.session())
        #expect(store.stored == Samples.session())
    }

    @Test("The address is trimmed, an empty code is not sent, and a given code is")
    func credentialsSent() async throws {
        let gateway = FakeAuthGateway(logInResults: [.success(Samples.session()), .success(Samples.session())])
        let logIn = LogIn(gateway: gateway, store: store)

        _ = try await logIn.execute(email: "  tech1@triage.test \n", password: "pw", code: "  ", deviceName: "iPhone")
        _ = try await logIn.execute(email: "tech1@triage.test", password: "pw", code: " 123456 ", deviceName: "iPhone")

        let sent = await gateway.receivedCredentials
        #expect(sent.map(\.email) == ["tech1@triage.test", "tech1@triage.test"])
        #expect(sent.map(\.code) == [nil, "123456"])
        #expect(sent.allSatisfy { $0.deviceName == "iPhone" })
    }

    @Test(
        "Missing fields are refused without any request",
        arguments: [
            ("", "secret", ValidationIssue.emailRequired),
            ("   ", "secret", .emailRequired),
            ("tech1@triage.test", "", .passwordRequired),
            ("tech1@triage.test", "   ", .passwordRequired),
        ]
    )
    func missingFields(email: String, password: String, issue: ValidationIssue) async {
        let gateway = FakeAuthGateway()
        let logIn = LogIn(gateway: gateway, store: store)

        await #expect(throws: TriageError.rejected(issue)) {
            try await logIn.execute(email: email, password: password, code: nil, deviceName: "iPhone")
        }

        #expect(await gateway.receivedCredentials.isEmpty)
    }

    @Test("A refusal of the server is passed on and nothing is stored")
    func refusal() async {
        let askingForCode = TriageError.invalid(message: "Code requis.", fieldErrors: ["code": ["Code requis."]])
        let logIn = LogIn(gateway: FakeAuthGateway(logInResults: [.failure(askingForCode)]), store: store)

        await #expect(throws: askingForCode) {
            try await logIn.execute(email: "tech1@triage.test", password: "secret", code: nil, deviceName: "iPhone")
        }

        #expect(store.stored == nil)
    }

    @Test("A session that cannot be stored is reported")
    func storageFailure() async {
        let gateway = FakeAuthGateway(logInResults: [.success(Samples.session())])
        let logIn = LogIn(gateway: gateway, store: InMemoryCredentialStore(failsOnSave: true))

        await #expect(throws: TriageError.storageUnavailable) {
            try await logIn.execute(email: "tech1@triage.test", password: "secret", code: nil, deviceName: "iPhone")
        }
    }
}

@Suite("Log out")
struct LogOutTests {
    @Test("Logging out forgets the session and revokes the token")
    func forgetsAndRevokes() async {
        let store = InMemoryCredentialStore(session: Samples.session(token: "1|to-revoke"))
        let gateway = FakeAuthGateway()

        await LogOut(gateway: gateway, store: store).execute()

        #expect(store.stored == nil)
        #expect(await gateway.revokedTokens == [AccessToken("1|to-revoke")])
    }

    @Test("The session is forgotten even when the server cannot be reached")
    func forgetsWhenOffline() async {
        let store = InMemoryCredentialStore(session: Samples.session())

        await LogOut(gateway: FakeAuthGateway(logOutError: .offline), store: store).execute()

        #expect(store.stored == nil)
    }

    @Test("Without a session there is nothing to revoke")
    func nothingToRevoke() async {
        let gateway = FakeAuthGateway()

        await LogOut(gateway: gateway, store: InMemoryCredentialStore()).execute()

        #expect(await gateway.revokedTokens.isEmpty)
    }
}

@Suite("Restore the session")
struct RestoreSessionTests {
    @Test("A valid session kept by a previous launch is restored")
    func restoresAValidSession() {
        let store = InMemoryCredentialStore(session: Samples.session())
        let keeper = SessionKeeper(store: store, now: { Samples.now })

        #expect(RestoreSession(keeper: keeper).execute() == Samples.session())
    }

    @Test("An expired session is not restored, and it is forgotten")
    func forgetsAnExpiredSession() {
        let store = InMemoryCredentialStore(session: Samples.session(expiresAt: Samples.now))
        let keeper = SessionKeeper(store: store, now: { Samples.now })

        #expect(RestoreSession(keeper: keeper).execute() == nil)
        #expect(store.stored == nil)
    }

    @Test("Without a stored session there is nothing to restore")
    func noSession() {
        let keeper = SessionKeeper(store: InMemoryCredentialStore(), now: { Samples.now })

        #expect(RestoreSession(keeper: keeper).execute() == nil)
    }
}
