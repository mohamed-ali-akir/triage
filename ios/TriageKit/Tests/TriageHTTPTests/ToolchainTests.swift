import Foundation
import Testing

@testable import TriageHTTP

/// Checks that JSON written by Laravel (snake_case keys) can be decoded on this platform.
@Suite("Toolchain")
struct ToolchainTests {
    private struct Sample: Decodable, Equatable {
        let isLate: Bool
        let resolveDeadline: String?
    }

    @Test("Snake case keys are converted to Swift property names")
    func snakeCaseKeys() throws {
        let json = Data(#"{"is_late": true, "resolve_deadline": null}"#.utf8)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        let sample = try decoder.decode(Sample.self, from: json)

        #expect(sample == Sample(isLate: true, resolveDeadline: nil))
    }
}
