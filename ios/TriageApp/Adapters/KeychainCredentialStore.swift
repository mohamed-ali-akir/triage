import Foundation
import Security
import TriageApplication
import TriageDomain

/// Keeps the session in the Keychain of the device.
///
/// The item is readable only while the device is unlocked and never leaves it: it is not in the
/// backups and does not move to a new iPhone (`WhenUnlockedThisDeviceOnly`). The password is
/// never stored; only the token, its expiry and the profile of the technician are.
struct KeychainCredentialStore: CredentialStore {
    private let service: String
    private let account = "session"

    init(service: String = "fr.triage.TriageApp.session") {
        self.service = service
    }

    func load() throws -> Session? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = item as? Data else {
            throw TriageError.storageUnavailable
        }

        // An item written by an older version that cannot be read any more: start again from the
        // login screen rather than failing at every launch.
        guard let session = try? JSONDecoder().decode(Session.self, from: data) else {
            try clear()
            return nil
        }
        return session
    }

    func save(_ session: Session) throws {
        let data = try JSONEncoder().encode(session)
        try clear()

        var item = baseQuery
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            throw TriageError.storageUnavailable
        }
    }

    func clear() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TriageError.storageUnavailable
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
