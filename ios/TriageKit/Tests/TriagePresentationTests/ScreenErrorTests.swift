import Testing
import TriageDomain
import TriagePresentation

@Suite("Screen error")
struct ScreenErrorTests {
    private struct ForeignError: Error {}

    @Test(
        "Each error of the domain has its case on screen, with the message of the server",
        arguments: [
            (TriageError.offline, ScreenError.offline),
            (.rateLimited(retryAfterSeconds: 30), .rateLimited(retryAfterSeconds: 30)),
            (.rateLimited(retryAfterSeconds: nil), .rateLimited(retryAfterSeconds: nil)),
            (.forbidden(message: "Le ticket est clos."), .forbidden(message: "Le ticket est clos.")),
            (.notFound, .notFound),
            (
                .invalid(message: "Code requis.", fieldErrors: ["code": ["Code requis."]]),
                .invalid(message: "Code requis.", fieldErrors: ["code": ["Code requis."]])
            ),
            (.rejected(.messageTooShort(minimum: 2)), .rejected(.messageTooShort(minimum: 2))),
            (.server(status: 503), .server),
            (.storageUnavailable, .storageUnavailable),
            (.unexpectedResponse, .unexpected),
            // The view models report an expired session before translating an error.
            (.sessionExpired, .unexpected),
        ]
    )
    func translation(error: TriageError, expected: ScreenError) {
        #expect(ScreenError(error) == expected)
    }

    @Test("An error that does not come from the domain is unexpected")
    func foreignError() {
        #expect(ScreenError(ForeignError()) == .unexpected)
    }
}
