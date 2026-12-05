import Foundation
import Security

/// Who is signed in, on which server: kept in the keychain, in a group the
/// app and its share extension both read, so that what is shared from
/// another app is stashed into the account the app signed into.
///
/// The password is kept too. stash's sessions live in its server's memory and
/// go with every restart — every deploy — so a share that finds its session
/// gone signs in again with it rather than asking (see StashAPI.renew).
struct Session: Codable, Equatable {
    var server: String
    var username: String
    var password: String
    /// The `stash_session` cookie the server handed out.
    var token: String
}

enum Keychain {
    private static let service = "com.gcc3.stash.session"
    private static let account = "session"

    /// The access group the app and the extension share: the team's prefix
    /// and com.gcc3.stash, written into each Info.plist at build time.
    private static var group: String? {
        (Bundle.main.object(forInfoDictionaryKey: "StashKeychainGroup") as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func query(grouped: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if grouped, let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }

    static func load() -> Session? {
        // In the shared group first; then wherever an unsigned build (the
        // simulator's) could keep it, which is the app's own.
        for grouped in [true, false] {
            var query = query(grouped: grouped)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
               let data = result as? Data,
               let session = try? JSONDecoder().decode(Session.self, from: data) {
                return session
            }
        }
        return nil
    }

    static func save(_ session: Session) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        clear()
        for grouped in [true, false] {
            var query = query(grouped: grouped)
            query[kSecValueData as String] = data
            // Readable by the extension while the phone is locked again after
            // its first unlock: a share can come from anywhere.
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            // A build without the group's entitlement is refused the group
            // (errSecMissingEntitlement); it keeps it as its own instead.
            if SecItemAdd(query as CFDictionary, nil) == errSecSuccess { return }
        }
    }

    static func clear() {
        SecItemDelete(query(grouped: true) as CFDictionary)
        SecItemDelete(query(grouped: false) as CFDictionary)
    }
}
