import Foundation
import Security

/// API key storage in the iOS Keychain.
/// `kSecClassGenericPassword` with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
enum KeychainStore {
    private static let service = "app.lijunjie.hermes"
    private static let account = "openai_api_key"

    enum KeychainError: Error, LocalizedError {
        case unhandled(OSStatus)
        case encoding

        var errorDescription: String? {
            switch self {
            case .unhandled(let s): "Keychain error \(s)"
            case .encoding: "Keychain encoding failed"
            }
        }
    }

    @discardableResult
    static func save(apiKey: String) throws -> Bool {
        guard let data = apiKey.data(using: .utf8) else { throw KeychainError.encoding }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        // Delete first to make save idempotent (avoids errSecDuplicateItem).
        SecItemDelete(query as CFDictionary)

        var attrs = query
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attrs as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unhandled(status) }
        return true
    }

    static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let s = String(data: data, encoding: .utf8) else { return nil }
        return s
    }

    @discardableResult
    static func delete() throws -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandled(status)
        }
        return status == errSecSuccess
    }
}
