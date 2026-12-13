import Foundation
import OSLog
import TriageHTTP

/// Requests are logged for debugging without their content: the address names a ticket, so it is
/// private (hidden from the logs of a device unless it is attached to Xcode). Headers and bodies
/// are never logged.
private let log = Logger(subsystem: "fr.triage.TriageApp", category: "api")

/// Sends the requests of the API client with `URLSession`.
///
/// The session is ephemeral: no cookie, no cache on disk. The answers hold personal data and the
/// API authenticates with the token alone.
struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    init(session: URLSession = URLSessionHTTPClient.makeSession()) {
        self.session = session
    }

    static func makeSession(protocolClasses: [AnyClass]? = nil) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 20
        configuration.waitsForConnectivity = false
        if let protocolClasses {
            configuration.protocolClasses = protocolClasses
        }
        return URLSession(configuration: configuration)
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.httpBody = request.body
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }

        let data: Data
        let response: URLResponse
        do {
            let answer = try await session.data(for: urlRequest)
            data = answer.0
            response = answer.1
        } catch let error as URLError where error.code == .cancelled {
            // URLSession reports a cancelled task as an error: the client must see a cancellation,
            // not an unreachable server.
            throw CancellationError()
        }
        guard let response = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        var headers: [String: String] = [:]
        for (name, value) in response.allHeaderFields {
            if let name = name as? String, let value = value as? String {
                headers[name] = value
            }
        }

        let method = request.method.rawValue
        let path = request.url.path()
        log.debug("\(method, privacy: .public) \(path, privacy: .private) \(response.statusCode, privacy: .public)")

        return HTTPResponse(status: response.statusCode, headers: headers, body: data)
    }
}
