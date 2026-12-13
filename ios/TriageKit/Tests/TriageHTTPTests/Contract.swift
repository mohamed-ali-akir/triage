import Foundation

@testable import TriageHTTP

/// A response recorded by the Laravel test `ApiContractTest` in `contracts/api-v1/`.
enum Contract {
    /// `contracts/api-v1/`, found from this file: Tests/TriageHTTPTests → repository root.
    static let directory: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 {
            url = url.deletingLastPathComponent()
        }
        return url.appendingPathComponent("contracts/api-v1", isDirectory: true)
    }()

    static func names() throws -> Set<String> {
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        return Set(files.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(".json".count)) })
    }

    static func response(_ name: String) throws -> HTTPResponse {
        let data = try Data(contentsOf: directory.appendingPathComponent("\(name).json"))
        guard
            let file = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let status = file["status"] as? Int,
            let headers = file["headers"] as? [String: String]
        else {
            throw ContractError.malformed(name)
        }

        var body = Data()
        if let content = file["body"], !(content is NSNull) {
            body = try JSONSerialization.data(withJSONObject: content)
        }

        return HTTPResponse(status: status, headers: headers, body: body)
    }

    enum ContractError: Error {
        case malformed(String)
    }
}

/// Answers each request with the next prepared response, and keeps the requests it received.
actor FakeHTTPClient: HTTPClient {
    private var responses: [Result<HTTPResponse, any Error>]
    private(set) var requests: [HTTPRequest] = []

    init(_ responses: [HTTPResponse]) {
        self.responses = responses.map { .success($0) }
    }

    init(failingWith error: any Error) {
        self.responses = [.failure(error)]
    }

    static func answering(_ contract: String) throws -> FakeHTTPClient {
        FakeHTTPClient([try Contract.response(contract)])
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        guard !responses.isEmpty else {
            throw NoResponse()
        }
        return try responses.removeFirst().get()
    }

    var lastRequest: HTTPRequest? { requests.last }
}

/// What a client throws when no answer arrived at all.
struct NoResponse: Error {}

/// The body of a request, as a JSON object.
func jsonObject(_ body: Data?) throws -> [String: Any]? {
    guard let body else {
        return nil
    }
    return try JSONSerialization.jsonObject(with: body) as? [String: Any]
}
