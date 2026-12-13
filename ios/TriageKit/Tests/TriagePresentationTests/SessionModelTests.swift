import Testing
import TriageApplication
import TriageDomain
import TriagePresentation
import TriageTestSupport

@Suite("Session model")
@MainActor
struct SessionModelTests {
    private let gateway = FakeAuthGateway()

    private func makeModel(store: InMemoryCredentialStore) -> SessionModel {
        SessionModel(
            restoreSession: RestoreSession(keeper: SessionKeeper(store: store, now: { Samples.now })),
            logOut: LogOut(gateway: gateway, store: store)
        )
    }

    @Test("A valid session kept by a previous launch is restored")
    func restoresTheSession() {
        let model = makeModel(store: InMemoryCredentialStore(session: Samples.session()))

        model.restore()

        #expect(model.session == Samples.session())
        #expect(model.isLoggedIn)
    }

    @Test("An expired session is not restored")
    func expiredSession() {
        let model = makeModel(store: InMemoryCredentialStore(session: Samples.session(expiresAt: Samples.now)))

        model.restore()

        #expect(model.session == nil)
        #expect(!model.isLoggedIn)
    }

    @Test("A screen that meets an expired session sends back to the login screen, which says why")
    func expiry() {
        let model = makeModel(store: InMemoryCredentialStore())
        model.didLogIn(Samples.session())

        model.sessionDidExpire()

        #expect(model.session == nil)
        #expect(model.didExpire)

        model.didLogIn(Samples.session())

        #expect(model.isLoggedIn)
        #expect(!model.didExpire)
    }

    @Test("A late refusal after a logout does not show the expiry")
    func expiryWithoutSession() {
        let model = makeModel(store: InMemoryCredentialStore())

        model.sessionDidExpire()

        #expect(!model.didExpire)
    }

    @Test("Logging out forgets the session on the device and revokes the token")
    func logOut() async {
        let store = InMemoryCredentialStore(session: Samples.session())
        let model = makeModel(store: store)
        model.restore()

        await model.logOut()

        #expect(model.session == nil)
        #expect(!model.didExpire)
        #expect(store.stored == nil)
        #expect(await gateway.revokedTokens == [Samples.session().token])
    }

    @Test("The refusal of an old token does not end the session opened since")
    func expiryOfAnOldToken() {
        let model = makeModel(store: InMemoryCredentialStore())
        model.didLogIn(Samples.session(token: "2|new"))

        model.sessionDidExpire(for: AccessToken("1|old"))

        #expect(model.session == Samples.session(token: "2|new"))
        #expect(!model.didExpire)

        model.sessionDidExpire(for: AccessToken("2|new"))

        #expect(model.session == nil)
        #expect(model.didExpire)
    }
}
