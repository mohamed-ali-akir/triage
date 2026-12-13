import Foundation
import Testing
import TriageHTTP

@testable import TriageApp

/// Answers the requests of a test session without any network, and records what it received.
final class StubURLProtocol: URLProtocol {
    struct Received: Sendable {
        let method: String?
        let url: URL?
        let headers: [String: String]
        let body: Data?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var answer: (status: Int, headers: [String: String], body: Data)?
    nonisolated(unsafe) private static var failure: URLError?
    nonisolated(unsafe) private static var received: [Received] = []

    static func prepare(status: Int, headers: [String: String], body: Data) {
        lock.withLock {
            answer = (status, headers, body)
            failure = nil
            received = []
        }
    }

    static func prepareFailure(_ error: URLError) {
        lock.withLock {
            answer = nil
            failure = error
            received = []
        }
    }

    static var requests: [Received] {
        lock.withLock { received }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if let failure = Self.lock.withLock({ Self.failure }) {
            client?.urlProtocol(self, didFailWithError: failure)
            return
        }

        let prepared = Self.lock.withLock {
            Self.received.append(
                Received(
                    method: request.httpMethod,
                    url: request.url,
                    headers: request.allHTTPHeaderFields ?? [:],
                    body: request.httpBody ?? Self.read(request.httpBodyStream)
                )
            )
            return Self.answer
        }

        guard let prepared, let url = request.url,
            let response = HTTPURLResponse(
                url: url,
                statusCode: prepared.status,
                httpVersion: "HTTP/1.1",
                headerFields: prepared.headers
            )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: prepared.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream?) -> Data? {
        guard let stream else {
            return nil
        }
        stream.open()
        defer { stream.close() }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1_024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 {
                break
            }
            data.append(buffer, count: count)
        }
        return data
    }
}

// The stub is shared: the tests that use it run one after the other.
@Suite("URLSession client", .serialized)
struct URLSessionHTTPClientTests {
    private let client = URLSessionHTTPClient(
        session: URLSessionHTTPClient.makeSession(protocolClasses: [StubURLProtocol.self])
    )

    @Test("The request is sent with its method, headers and body")
    func sendsRequest() async throws {
        StubURLProtocol.prepare(status: 201, headers: ["Content-Type": "application/json"], body: Data("{}".utf8))
        let url = try #require(URL(string: "https://support.example.com/api/v1/tickets/1/messages"))
        let request = HTTPRequest(
            method: .post,
            url: url,
            headers: ["Authorization": "Bearer 1|token", "Accept": "application/json"],
            body: Data(#"{"body":"Bonjour"}"#.utf8)
        )

        _ = try await client.send(request)

        let received = try #require(StubURLProtocol.requests.first)
        #expect(received.method == "POST")
        #expect(received.url == url)
        #expect(received.headers["Authorization"] == "Bearer 1|token")
        #expect(received.headers["Accept"] == "application/json")
        #expect(received.body == Data(#"{"body":"Bonjour"}"#.utf8))
    }

    @Test("The answer keeps its status, headers and body, whatever the status")
    func returnsAnswer() async throws {
        StubURLProtocol.prepare(status: 429, headers: ["Retry-After": "60"], body: Data(#"{"message":"Trop"}"#.utf8))
        let url = try #require(URL(string: "https://support.example.com/api/v1/login"))

        let response = try await client.send(HTTPRequest(method: .post, url: url, headers: [:], body: nil))

        #expect(response.status == 429)
        #expect(response.headers["retry-after"] == "60")
        #expect(response.body == Data(#"{"message":"Trop"}"#.utf8))
    }

    @Test("A cancelled task is a cancellation, not an unreachable server")
    func cancelled() async throws {
        StubURLProtocol.prepareFailure(URLError(.cancelled))
        let url = try #require(URL(string: "https://support.example.com/api/v1/tickets"))

        await #expect(throws: CancellationError.self) {
            try await client.send(HTTPRequest(method: .get, url: url, headers: [:], body: nil))
        }
    }

    @Test("No network is passed on as an error of URLSession")
    func offline() async throws {
        StubURLProtocol.prepareFailure(URLError(.notConnectedToInternet))
        let url = try #require(URL(string: "https://support.example.com/api/v1/tickets"))

        await #expect(throws: URLError.self) {
            try await client.send(HTTPRequest(method: .get, url: url, headers: [:], body: nil))
        }
    }

    @Test("The session keeps no cookie and no cache")
    func ephemeralSession() {
        let configuration = URLSessionHTTPClient.makeSession().configuration

        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
    }
}
