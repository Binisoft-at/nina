#if os(iOS) || os(macOS)
import Foundation
import Security
import BinisoftKit
import NinaCore

/// Round 10 ("Nina calls you"): the ElevenLabs key Maria and Hera already use – one generic
/// password in the Keychain group every Binisoft app shares (Info.plist
/// `BinisoftSharedKeychainGroup`), synchronizable through iCloud Keychain: service
/// `at.binisoft.shared`, account `elevenlabs.apiKey` (`ElevenLabsVoice.keychainService` /
/// `keychainAccount`). Pasted once in any of the apps, Nina's voice can use it.
///
/// Read with the data-protection keychain and any synchronizable state; saved synchronizable,
/// readable after the first unlock. Deleting removes it for every Binisoft app on every device of
/// the owner, so Settings says so before it deletes. The key is never logged or shown.
enum ElevenLabsKeychain {
    /// Where the key was saved.
    enum Location: Equatable {
        /// Shared by every Binisoft app.
        case shared
        /// Only Nina (the shared group wasn't available: unsigned builds).
        case thisApp
    }

    struct SaveError: Error, Equatable {
        let status: OSStatus

        var message: String {
            "The key couldn't be saved in the Keychain (error \(status)). Restart the device and try again."
        }
    }

    /// The saved key, or nil.
    static func read(identifiers: AppIdentifiers = .main) -> String? {
        if let group = identifiers.sharedKeychainGroup, let key = copy(group: group) { return key }
        return copy(group: nil)
    }

    /// A key is saved (without handing it out).
    static func hasKey(identifiers: AppIdentifiers = .main) -> Bool {
        read(identifiers: identifiers) != nil
    }

    /// Saves `key`, replacing any earlier one (for every Binisoft app).
    @discardableResult
    static func save(_ key: String, identifiers: AppIdentifiers = .main) throws -> Location {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let data = Data(trimmed.utf8)
        deleteAll()
        if let group = identifiers.sharedKeychainGroup {
            let status = add(data, group: group)
            if status == errSecSuccess {
                AppLog.info("ElevenLabs key saved (shared by all Binisoft apps)", category: "call")
                return .shared
            }
            AppLog.notice("ElevenLabs key: shared keychain group unavailable (\(status)) – saving for Nina only", category: "call")
        } else {
            AppLog.notice("ElevenLabs key: no shared keychain group in Info.plist – saving for Nina only", category: "call")
        }
        let status = add(data, group: nil)
        guard status == errSecSuccess else {
            AppLog.error("ElevenLabs key: Keychain save failed (\(status))", category: "call")
            throw SaveError(status: status)
        }
        AppLog.info("ElevenLabs key saved (Nina only)", category: "call")
        return .thisApp
    }

    /// Removes the key from every Binisoft app on every device (iCloud Keychain syncs it).
    static func delete() {
        deleteAll()
        AppLog.notice("ElevenLabs key removed", category: "call")
    }

    private static func copy(group: String?) -> String? {
        var query = baseQuery(group: group)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data,
              let key = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else {
            if status != errSecSuccess, status != errSecItemNotFound, status != errSecMissingEntitlement {
                AppLog.warning("ElevenLabs key: Keychain read failed (\(status))", category: "call")
            }
            return nil
        }
        return key
    }

    private static func add(_ data: Data, group: String?) -> OSStatus {
        var attributes = baseQuery(group: group)
        attributes[kSecValueData as String] = data
        attributes[kSecAttrSynchronizable as String] = true
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        attributes[kSecAttrLabel as String] = "ElevenLabs API key (Binisoft apps)"
        return SecItemAdd(attributes as CFDictionary, nil)
    }

    private static func deleteAll() {
        var query = baseQuery(group: nil)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess, status != errSecItemNotFound {
            AppLog.warning("ElevenLabs key: Keychain delete failed (\(status))", category: "call")
        }
    }

    private static func baseQuery(group: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: ElevenLabsVoice.keychainService,
            kSecAttrAccount as String: ElevenLabsVoice.keychainAccount,
            kSecUseDataProtectionKeychain as String: true,
        ]
        if let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }
}
#endif
