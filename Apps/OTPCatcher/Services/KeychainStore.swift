import Foundation
import OTPCatcherCore
import Security

/// OAuth secrets for OTP Catcher.
///
/// Uses the **data-protection** keychain (`kSecUseDataProtectionKeychain`) so access
/// follows the app's team ID + `keychain-access-groups`, not the login.keychain ACL
/// that is tied to each rebuild's code signature (the dialog Luis saw).
///
/// File-based login.keychain items from older builds are copied once, then deleted.
/// After the first successful `get`/`preload`, values live in memory so the 12-second
/// Gmail poll never calls SecItem again.
enum KeychainStore {
    enum KeychainError: Error {
        case status(OSStatus)
    }

    private static let service = AppConstants.keychainService
    private static let migratedFlag = "keychain.dataprotection.migrated"
    private static let lock = NSLock()
    private static var memory: [String: String] = [:]
    private static var resolved: Set<String> = []
    private static var skipKeychain = false
    private static var didAttemptLegacyMigrate = false

    static func set(_ value: String, account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        memory[account] = value
        resolved.insert(account)
        do {
            try write(value, account: account, dataProtection: true)
            deleteSilent(account: account, dataProtection: false)
            UserDefaults.standard.set(true, forKey: migratedFlag)
        } catch KeychainError.status(let status) where isEntitlementFailure(status) {
            try write(value, account: account, dataProtection: false)
        }
    }

    static func get(_ account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        migrateLegacyIfNeededLocked()
        if let cached = memory[account] { return cached }
        if resolved.contains(account) || skipKeychain { return memory[account] }

        if let value = read(account: account, dataProtection: true, allowPrompt: false) {
            remember(value, account: account)
            return value
        }
        resolved.insert(account)
        return nil
    }

    static func delete(_ account: String) {
        lock.lock()
        defer { lock.unlock() }
        memory.removeValue(forKey: account)
        resolved.insert(account)
        deleteSilent(account: account, dataProtection: true)
        deleteSilent(account: account, dataProtection: false)
    }

    /// Load several accounts at launch. Later `get` calls hit memory only.
    static func preload(_ accounts: [String]) {
        for account in accounts {
            _ = get(account)
        }
    }

    // MARK: - Migration

    /// One `SecItemCopyMatching` over the whole service so the login-keychain
    /// dialog appears at most once, not once per account per poll.
    private static func migrateLegacyIfNeededLocked() {
        if didAttemptLegacyMigrate { return }
        didAttemptLegacyMigrate = true
        if skipKeychain { return }
        if UserDefaults.standard.bool(forKey: migratedFlag) { return }

        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
            kSecReturnData as String: true,
            kSecUseDataProtectionKeychain as String: false,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            UserDefaults.standard.set(true, forKey: migratedFlag)
            return
        }
        if isCanceled(status) {
            skipKeychain = true
            return
        }
        guard status == errSecSuccess else { return }

        let rows: [[String: Any]]
        if let many = result as? [[String: Any]] {
            rows = many
        } else if let one = result as? [String: Any] {
            rows = [one]
        } else {
            return
        }

        var wroteDP = false
        for row in rows {
            guard let account = row[kSecAttrAccount as String] as? String,
                  let data = row[kSecValueData as String] as? Data,
                  let value = String(data: data, encoding: .utf8)
            else { continue }
            remember(value, account: account)
            if (try? write(value, account: account, dataProtection: true)) != nil {
                wroteDP = true
            }
        }
        if wroteDP {
            var del: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecUseDataProtectionKeychain as String: false,
                kSecUseAuthenticationUI as String: kSecUseAuthenticationUIFail,
            ]
            _ = SecItemDelete(del as CFDictionary)
            UserDefaults.standard.set(true, forKey: migratedFlag)
        }
    }

    // MARK: - Memory

    private static func remember(_ value: String, account: String) {
        memory[account] = value
        resolved.insert(account)
    }

    // MARK: - Queries

    private static func baseQuery(account: String, dataProtection: Bool) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: dataProtection,
        ]
    }

    private static func read(account: String, dataProtection: Bool, allowPrompt: Bool) -> String? {
        var query = baseQuery(account: account, dataProtection: dataProtection)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if !allowPrompt {
            query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data {
            return String(data: data, encoding: .utf8)
        }
        return nil
    }

    private static func write(_ value: String, account: String, dataProtection: Bool) throws {
        let data = Data(value.utf8)
        let query = baseQuery(account: account, dataProtection: dataProtection)
        let attributes: [String: Any] = [kSecValueData as String: data]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecSuccess { return }
        if update != errSecItemNotFound {
            throw KeychainError.status(update)
        }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecAttrLabel as String] = "OTP Catcher"
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecSuccess { return }
        if status == errSecDuplicateItem {
            let retry = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            guard retry == errSecSuccess else { throw KeychainError.status(retry) }
            return
        }
        throw KeychainError.status(status)
    }

    private static func deleteSilent(account: String, dataProtection: Bool) {
        var query = baseQuery(account: account, dataProtection: dataProtection)
        query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        _ = SecItemDelete(query as CFDictionary)
    }

    private static func isCanceled(_ status: OSStatus) -> Bool {
        status == errSecUserCanceled || status == errSecAuthFailed || status == errSecInteractionNotAllowed
    }

    private static func isEntitlementFailure(_ status: OSStatus) -> Bool {
        status == -34018 || status == errSecNoAccessForItem || status == errSecParam
    }
}
