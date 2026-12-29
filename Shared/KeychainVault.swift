import Foundation
import Security

protocol UsageVault: Sendable {
    func read() throws -> UsageState?
    func replace(with state: UsageState) throws
    func update(_ state: UsageState, replacing revision: UUID) throws -> Bool
    func clear() throws
}

/// A single item makes changes atomic across the app and its extension. Using a different
/// account UUID per revision prevents a late network response from reviving a deleted session.
struct KeychainVault: UsageVault {
    let service: String
    let accessGroup: String

    static var shared: Self {
        let info = Bundle.main.infoDictionary
        return Self(service: (info?["BaseID"] as? String ?? "") + ".usage.v1",
                    accessGroup: info?["SessionGroup"] as? String ?? "")
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrAccessGroup as String: accessGroup,
         kSecAttrService as String: service,
         kSecAttrSynchronizable as String: false]
    }

    private func attributes(_ state: UsageState) throws -> [String: Any] {
        [kSecAttrAccount as String: state.revision.uuidString,
         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
         kSecValueData as String: try JSONEncoder().encode(state)]
    }

    private func check(_ status: OSStatus) throws {
        switch status {
        case errSecSuccess: break
        case errSecInteractionNotAllowed, errSecNotAvailable: throw PortalError.locked
        default: throw PortalError.storage
        }
    }

    func read() throws -> UsageState? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = item as? Data, let state = try? JSONDecoder().decode(UsageState.self, from: data)
        else { throw PortalError.storage }
        return state
    }

    func replace(with state: UsageState) throws {
        let values = try attributes(state)
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            let item = query.merging(values) { _, value in value }
            try check(SecItemAdd(item as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    func update(_ state: UsageState, replacing revision: UUID) throws -> Bool {
        var request = query
        request[kSecAttrAccount as String] = revision.uuidString
        let status = SecItemUpdate(request as CFDictionary, try attributes(state) as CFDictionary)
        if status == errSecItemNotFound { return false }
        try check(status)
        return true
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }
}
