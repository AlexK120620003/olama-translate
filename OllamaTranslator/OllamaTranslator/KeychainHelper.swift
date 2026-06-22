//
//  KeychainHelper.swift
//  OllamaTranslator
//
//  Tiny wrapper around the Security framework for secrets we want to
//  persist outside of UserDefaults (API keys etc.).
//

import Foundation
import Security

enum KeychainHelper {
    private static let service = "OllamaTranslator"

    static func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String:        kSecClassGenericPassword,
            kSecAttrService as String:  service,
            kSecAttrAccount as String:  account,
            kSecReturnData as String:   true,
            kSecMatchLimit as String:   kSecMatchLimitOne,
        ]
        var ref: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &ref)
        guard status == errSecSuccess,
              let data = ref as? Data,
              let s = String(data: data, encoding: .utf8) else { return nil }
        return s
    }

    @discardableResult
    static func write(_ value: String, account: String) -> Bool {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String:        kSecClassGenericPassword,
            kSecAttrService as String:  service,
            kSecAttrAccount as String:  account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
        ]
        // Try to update first; if the item doesn't exist yet, add it.
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return true }
        if updateStatus == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            return SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess
        }
        return false
    }

    @discardableResult
    static func delete(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String:        kSecClassGenericPassword,
            kSecAttrService as String:  service,
            kSecAttrAccount as String:  account,
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}

extension KeychainHelper {
    /// Convenience accessors for the keys we use in the app.
    enum Account {
        static let geminiAPIKey = "geminiAPIKey"
    }
}
