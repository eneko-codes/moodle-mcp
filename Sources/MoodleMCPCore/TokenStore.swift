import Foundation
import Security

public protocol TokenStore: Sendable {
    func readToken() throws(MoodleError) -> String
}

public protocol KeychainItems: Sendable {
    func copyMatching(_ query: [String: Any], _ result: inout CFTypeRef?) -> OSStatus
    func add(_ attributes: [String: Any]) -> OSStatus
    func delete(_ query: [String: Any]) -> OSStatus
    func disableInteraction()
}

public struct SystemKeychainItems: KeychainItems {
    public init() {}

    public func copyMatching(_ query: [String: Any], _ result: inout CFTypeRef?) -> OSStatus {
        SecItemCopyMatching(query as CFDictionary, &result)
    }

    public func add(_ attributes: [String: Any]) -> OSStatus { SecItemAdd(attributes as CFDictionary, nil) }

    public func delete(_ query: [String: Any]) -> OSStatus { SecItemDelete(query as CFDictionary) }

    public func disableInteraction() { SecKeychainSetUserInteractionAllowed(false) }
}

public struct KeychainTokenStore: TokenStore {
    public let service: String
    public let account: String
    public let allowsInteraction: Bool
    private let items: any KeychainItems

    public init(
        service: String = Configuration.keychainService, account: String,
        allowsInteraction: Bool = false, items: any KeychainItems = SystemKeychainItems()
    ) {
        self.service = service
        self.account = account
        self.allowsInteraction = allowsInteraction
        self.items = items
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func readToken() throws(MoodleError) -> String {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if !allowsInteraction {
            query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
            items.disableInteraction()
        }
        var result: CFTypeRef?
        let status = items.copyMatching(query, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let token = String(data: data, encoding: .utf8),
                !token.isEmpty
            else { throw .keychainFailure(status: status) }
            return token.trimmingCharacters(in: .whitespacesAndNewlines)
        case errSecItemNotFound:
            throw .tokenMissing
        case errSecInteractionNotAllowed, errSecAuthFailed, errSecUserCanceled:
            throw .tokenNeedsTrust(status: status)
        default:
            throw .keychainFailure(status: status)
        }
    }

    public func writeToken(_ token: String) throws(MoodleError) {
        let deleteStatus = items.delete(baseQuery)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw .keychainFailure(status: deleteStatus)
        }
        var attributes = baseQuery
        attributes[kSecValueData as String] = Data(token.utf8)
        attributes[kSecAttrLabel as String] = service
        attributes[kSecAttrDescription as String] = "Moodle web-service token"
        let addStatus = items.add(attributes)
        guard addStatus == errSecSuccess else { throw .keychainFailure(status: addStatus) }
    }
}
