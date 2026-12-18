import Foundation
import Security

public protocol TokenStore: Sendable {
    func readToken() throws(MoodleError) -> String
}

public struct KeychainTokenStore: TokenStore {
    public let service: String
    public let account: String
    public let allowsInteraction: Bool

    public init(
        service: String = Configuration.keychainService, account: String,
        allowsInteraction: Bool = false
    ) {
        self.service = service
        self.account = account
        self.allowsInteraction = allowsInteraction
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
            Self.disableKeychainInteraction()
        }
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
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
        let deleteStatus = SecItemDelete(baseQuery as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw .keychainFailure(status: deleteStatus)
        }
        var attributes = baseQuery
        attributes[kSecValueData as String] = Data(token.utf8)
        attributes[kSecAttrLabel as String] = service
        attributes[kSecAttrDescription as String] = "Moodle web-service token"
        let addStatus = SecItemAdd(attributes as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw .keychainFailure(status: addStatus) }
    }

    private static func disableKeychainInteraction() {
        SecKeychainSetUserInteractionAllowed(false)
    }
}
