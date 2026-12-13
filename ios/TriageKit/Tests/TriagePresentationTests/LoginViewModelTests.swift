import Testing
import TriageApplication
import TriageDomain
import TriagePresentation
import TriageTestSupport

@Suite("Login screen")
@MainActor
struct LoginViewModelTests {
    private let store = InMemoryCredentialStore()

    private func makeModel(gateway: FakeAuthGateway) -> LoginViewModel {
        let model = LoginViewModel(logIn: LogIn(gateway: gateway, store: store), deviceName: "iPhone de test")
        model.email = "tech1@triage.test"
        model.password = "password"
        return model
    }

    @Test("A successful login returns the session and wipes the password and the code")
    func success() async {
        let gateway = FakeAuthGateway(logInResults: [.success(Samples.session())])
        let model = makeModel(gateway: gateway)
        model.code = "123456"

        let session = await model.submit()

        #expect(session == Samples.session())
        #expect(model.password.isEmpty)
        #expect(model.code.isEmpty)
        #expect(model.email == "tech1@triage.test")
        #expect(model.error == nil)
        #expect(!model.isSubmitting)
        #expect(store.stored == Samples.session())

        let sent = await gateway.receivedCredentials
        #expect(sent.map(\.password) == ["password"])
        #expect(sent.map(\.deviceName) == ["iPhone de test"])
    }

    @Test("When the server asks for the code, the field appears and stays after another error")
    func asksForTheCode() async {
        let askingForCode = TriageError.invalid(message: "Code requis.", fieldErrors: ["code": ["Code requis."]])
        let gateway = FakeAuthGateway(
            logInResults: [.failure(askingForCode), .failure(.offline), .success(Samples.session())]
        )
        let model = makeModel(gateway: gateway)

        #expect(await model.submit() == nil)

        #expect(model.needsCode)
        #expect(model.error == .invalid(message: "Code requis.", fieldErrors: ["code": ["Code requis."]]))
        #expect(model.password == "password")

        model.code = "123456"
        _ = await model.submit()

        #expect(model.needsCode)
        #expect(model.error == .offline)

        #expect(await model.submit() == Samples.session())
        #expect(await gateway.receivedCredentials.map(\.code) == [nil, "123456", "123456"])
    }

    @Test("A refusal of the server is shown, and the fields are kept")
    func refusal() async {
        let refusal = TriageError.invalid(message: "Identifiants incorrects.", fieldErrors: ["email": ["Incorrect."]])
        let model = makeModel(gateway: FakeAuthGateway(logInResults: [.failure(refusal)]))

        #expect(await model.submit() == nil)

        #expect(model.error == .invalid(message: "Identifiants incorrects.", fieldErrors: ["email": ["Incorrect."]]))
        #expect(!model.needsCode)
        #expect(model.password == "password")
        #expect(!model.isSubmitting)
    }

    @Test("A missing field is refused without any request")
    func missingField() async {
        let gateway = FakeAuthGateway()
        let model = makeModel(gateway: gateway)
        model.password = ""

        #expect(await model.submit() == nil)

        #expect(model.error == .rejected(.passwordRequired))
        #expect(await gateway.receivedCredentials.isEmpty)
    }

    @Test("Changing any field clears the error")
    func editingClearsTheError() async {
        let model = makeModel(gateway: FakeAuthGateway())
        model.email = ""

        _ = await model.submit()
        #expect(model.error == .rejected(.emailRequired))
        model.email = "tech1@triage.test"
        #expect(model.error == nil)

        model.password = ""
        _ = await model.submit()
        #expect(model.error == .rejected(.passwordRequired))
        model.password = "password"
        #expect(model.error == nil)

        _ = await model.submit()
        #expect(model.error == .unexpected)
        model.code = "1"
        #expect(model.error == nil)
    }

    @Test("A second submission during the first one is ignored")
    func noDoubleSubmission() async {
        let gateway = FakeAuthGateway(logInResults: [.success(Samples.session()), .success(Samples.session())])
        let model = makeModel(gateway: gateway)
        await gateway.gate.close()

        let first = Task { await model.submit() }
        await waitUntil { model.isSubmitting }
        let second = await model.submit()
        await gateway.gate.open()

        #expect(second == nil)
        #expect(await first.value == Samples.session())
        #expect(await gateway.receivedCredentials.count == 1)
        #expect(!model.isSubmitting)
    }
}
