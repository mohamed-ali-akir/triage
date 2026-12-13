import Testing
import TriageDomain

@testable import TriagePresentation

/// A request cancelled because the screen went away is not an error to show.
@Suite("Cancellation")
@MainActor
struct CancellationTests {
    @Test("A cancellation shows nothing and does not end the session")
    func cancellation() {
        var expired = false

        let shown = ScreenError.reporting(CancellationError(), onSessionExpired: { expired = true })

        #expect(shown == nil)
        #expect(!expired)
    }

    @Test("An expired session shows nothing and is reported")
    func expiry() {
        var expired = false

        let shown = ScreenError.reporting(TriageError.sessionExpired, onSessionExpired: { expired = true })

        #expect(shown == nil)
        #expect(expired)
    }
}
