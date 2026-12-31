import Foundation
import Security

/// The keys notices are opened with, one for each origin that asked to send
/// them. Made on this device, given to that origin's page and to nobody
/// else, and kept in a keychain group the app shares with the extension that
/// opens them. Never in a backup, and never on another device.
public struct NoticeKeys: Sendable {
    /// The Info.plist key, in the app and in its notification service
    /// extension, that names the keychain group both may read. With it an
    /// app says it takes notifications.
    public static let groupKey = "HyperkitNoticeKeychainGroup"

    public static func group(in bundle: Bundle) -> String? {
        let named = bundle.object(forInfoDictionaryKey: groupKey) as? String
        return named?.isEmpty == false ? named : nil
    }

    let group: String?
    private static let service = "Hyperkit notices"

    public init(group: String?) { self.group = group }

    public init(bundle: Bundle = .main) { self.group = Self.group(in: bundle) }

    private func item(_ origin: String?) -> [CFString: Any] {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrSynchronizable: false,
            kSecUseDataProtectionKeychain: true,
        ]
        if let group { query[kSecAttrAccessGroup] = group }
        if let origin { query[kSecAttrAccount] = origin }
        return query
    }

    public func key(for origin: String) -> Data? {
        var query = item(origin)
        query[kSecReturnData] = true
        var found: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    /// The key for `origin`, made when there is none. Nil when the keychain
    /// will not keep one.
    public func make(for origin: String) -> Data? {
        if let kept = key(for: origin) { return kept }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        var new = item(origin)
        new[kSecValueData] = Data(bytes)
        // Read by the extension with the screen locked.
        new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess ? Data(bytes) : key(for: origin)
    }

    public func forget(_ origin: String) { SecItemDelete(item(origin) as CFDictionary) }

    public func all() -> [Data] {
        var query = item(nil)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitAll
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess else { return [] }
        return found as? [Data] ?? []
    }
}
