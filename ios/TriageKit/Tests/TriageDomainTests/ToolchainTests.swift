import Foundation
import Testing

@testable import TriageDomain

/// Checks that the toolchain offers what the domain needs, on Linux as on Apple platforms.
@Suite("Toolchain")
struct ToolchainTests {
    @Test("Dates of the API, written with a time zone offset, are read as instants")
    func iso8601DatesWithOffset() throws {
        let local = try Date("2026-11-23T12:19:50+01:00", strategy: .iso8601)
        let utc = try Date("2026-11-23T11:19:50Z", strategy: .iso8601)

        #expect(local == utc)
    }
}
