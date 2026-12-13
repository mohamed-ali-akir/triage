import Foundation
import Testing

/// Tests hosted in the application: they read its real Info.plist.
@Suite("Configuration")
struct ConfigurationTests {
    @Test("The address of the API is set for this build configuration")
    func apiBaseURLIsConfigured() throws {
        let value = try #require(Bundle.main.object(forInfoDictionaryKey: "TriageAPIBaseURL") as? String)
        let url = try #require(URL(string: value))

        // The address must end with a slash: the routes are resolved relative to it.
        #expect(url.path().hasSuffix("/api/v1/"))
    }
}

/// The Debug build talks to the local server over HTTP: the exception is limited to local addresses.
@Suite("App Transport Security in Debug")
struct DebugTransportSecurityTests {
    @Test("Only local addresses may be reached over HTTP")
    func localNetworkingOnly() throws {
        let settings = try #require(
            Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        )

        #expect(settings["NSAllowsLocalNetworking"] as? Bool == true)
        #expect(settings["NSAllowsArbitraryLoads"] == nil)
        #expect(settings["NSExceptionDomains"] == nil)
    }
}
