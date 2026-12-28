import Foundation
import LocalAuthentication
import OpenDirectory
import Security

/// The Mac password and the faces, in the login Keychain of this Mac. macOS lets only Jerox read them without asking.
/// The faces are there too, so nobody can swap in their own by changing a file.
enum FaceVault {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.jxngrx.jerox.faceid", kSecAttrAccount as String: account]
    }

    private static func read(_ account: String) -> Data? {
        #if JEROX_HARNESS
        return nil
        #else
        var lookup = query(account)
        lookup[kSecReturnData as String] = true
        var item: CFTypeRef?
        return SecItemCopyMatching(lookup as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
        #endif
    }

    @discardableResult private static func write(_ account: String, _ data: Data?) -> Bool {
        #if JEROX_HARNESS
        return true
        #else
        SecItemDelete(query(account) as CFDictionary)
        guard let data else { return true }
        var add = query(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecAttrLabel as String] = "Jerox Face ID"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        #endif
    }

    static var faces: [Face] { read("faces").flatMap { try? JSONDecoder().decode([Face].self, from: $0) } ?? [] }
    static func save(_ faces: [Face]) -> Bool { write("faces", faces.isEmpty ? nil : try? JSONEncoder().encode(faces)) }

    static var password: String? { read("password").flatMap { String(data: $0, encoding: .utf8) } }
    static func save(password: String?) -> Bool { write("password", password?.data(using: .utf8)) }

    /// Asks macOS whether this is the password of the current user.
    static func isRight(_ password: String) -> Bool {
        guard let node = try? ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeLocalNodes)),
              let user = try? node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil) else { return false }
        return (try? user.verifyPassword(password)) != nil
    }

    /// Touch ID or the Mac password, before anything about Face ID can be opened up.
    static func confirmOwner(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }
}
