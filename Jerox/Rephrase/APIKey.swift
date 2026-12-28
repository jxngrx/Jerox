import Foundation
import os
import Security

struct AIError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

enum APIKey {
    private static let log = Logger(subsystem: "com.jxngrx.jerox", category: "keychain")
    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.jxngrx.jerox",
            kSecAttrAccount as String: account,
        ]
    }

    static func read(_ account: String) -> String {
        #if JEROX_HARNESS
        return ""   // test mode never looks at the real Keychain
        #else
        var lookup = query(account)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else { return "" }
        return key
        #endif
    }

    static func write(_ account: String, _ value: String) {
        #if !JEROX_HARNESS
        let query = query(account)
        SecItemDelete(query as CFDictionary)
        let value = cleanAPIKey(value)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess {
            log.error("keychain write failed (\(status))")
        }
        #endif
    }
}
