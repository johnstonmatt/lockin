import Foundation
import Security
import LockInCore

enum LinearCredential {
    private static let service = "app.lockin.mac.linear"
    private static let account = "personal-api-key"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func read() throws -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
            throw LockInError("Couldn't read the Linear key from Keychain (\(status)).")
        }
        return key
    }
    static func save(_ key: String) throws {
        let data = Data(key.trimmed.utf8)
        guard !data.isEmpty else { throw LockInError("Enter a Linear personal API key.") }
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw LockInError("Couldn't save the Linear key in Keychain.") }
        } else if status != errSecSuccess { throw LockInError("Couldn't update the Linear key in Keychain.") }
    }
    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw LockInError("Couldn't remove the Linear key from Keychain.") }
    }
}

