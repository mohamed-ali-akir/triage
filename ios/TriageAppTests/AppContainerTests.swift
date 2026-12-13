import Foundation
import Testing
import TriageDomain
import TriageHTTP
import TriageTestSupport

@testable import TriageApp

/// Answers every request with the same status and an empty JSON object.
private struct StatusHTTPClient: HTTPClient {
    let status: Int

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        HTTPResponse(status: status, headers: [:], body: Data("{}".utf8))
    }
}

/// The composition: the screens built by the container share the session of the application.
@Suite("Composition")
@MainActor
struct AppContainerTests {
    private let baseURL = URL(string: "https://support.example.com/api/v1/")!

    @Test("A session kept on the device is restored at launch")
    func restore() {
        let store = InMemoryCredentialStore(session: Samples.session(expiresAt: .distantFuture))
        let container = AppContainer(baseURL: baseURL, http: StatusHTTPClient(status: 200), store: store)

        container.session.restore()

        #expect(container.session.isLoggedIn)
    }

    @Test("A token refused by the server sends back to the login screen, which says why")
    func expiredSession() async throws {
        let session = Samples.session(expiresAt: .distantFuture)
        let store = InMemoryCredentialStore(session: session)
        let container = AppContainer(baseURL: baseURL, http: StatusHTTPClient(status: 401), store: store)
        container.session.restore()
        let list = container.makeTicketList(for: session)

        await list.load()

        #expect(!container.session.isLoggedIn)
        #expect(container.session.didExpire)
        #expect(store.stored == nil)
    }
}
