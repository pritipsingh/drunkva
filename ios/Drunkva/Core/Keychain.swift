import Foundation
import Security

/// The bearer token lives here, not in UserDefaults.
///
/// UserDefaults is a plist in the app container - readable from a backup, and not
/// encrypted at rest. A credential belongs in the keychain even in a toy app.
enum Keychain {
    private static let service = "com.drunkva.app"

    static func set(_ value: String?, for account: String) {
        // Always clear first: SecItemUpdate has more edge cases than it is worth.
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)

        guard let value, let data = value.data(using: .utf8) else { return }

        var insert = query
        insert[kSecValueData as String] = data
        // Available after first unlock, so a background refresh still works, but
        // never syncs to iCloud or leaves the device.
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(insert as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8)
        else { return nil }
        return value
    }

    static func clear(_ account: String) {
        set(nil, for: account)
    }
}
