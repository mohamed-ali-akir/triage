import Foundation
import Security
import Testing
import TriageDomain
import TriageTestSupport

@testable import TriageApp

/// Runs on the simulator, against its real Keychain. Each test uses its own service name.
@Suite("Keychain")
struct KeychainCredentialStoreTests {
    private let service = "fr.triage.tests.\(UUID().uuidString)"

    private var store: KeychainCredentialStore { KeychainCredentialStore(service: service) }

    @Test("Nothing is stored at first")
    func emptyAtFirst() throws {
        #expect(try store.load() == nil)
    }

    @Test("A saved session is loaded back")
    func saveAndLoad() throws {
        let session = Samples.session()
        defer { try? store.clear() }

        try store.save(session)

        #expect(try store.load() == session)
    }

    @Test("Saving again replaces the session")
    func replace() throws {
        defer { try? store.clear() }

        try store.save(Samples.session(token: "1|first"))
        try store.save(Samples.session(token: "2|second"))

        #expect(try store.load()?.token == AccessToken("2|second"))
    }

    @Test("Clearing removes the session, and clearing twice is not an error")
    func clear() throws {
        try store.save(Samples.session())

        try store.clear()
        try store.clear()

        #expect(try store.load() == nil)
    }

    @Test("The item is readable only on this device, while it is unlocked")
    func accessibility() throws {
        defer { try? store.clear() }
        try store.save(Samples.session())

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess)
        let attributes = try #require(item as? [String: Any])

        let accessible = attributes[kSecAttrAccessible as String] as? String
        #expect(accessible == kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
    }

    @Test("An unreadable item is removed instead of failing at every launch")
    func unreadableItem() throws {
        defer { try? store.clear() }
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "session",
            kSecValueData as String: Data("not json".utf8),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)

        #expect(try store.load() == nil)
        #expect(try store.load() == nil)
    }
}
