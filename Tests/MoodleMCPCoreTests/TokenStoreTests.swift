import Foundation
import Security
import Synchronization
import Testing

@testable import MoodleMCPCore

final class FakeKeychain: KeychainItems {
    struct State {
        var items: [String: Data] = [:]
        var refusal: OSStatus?
        var silentReads = 0
        var dialogReads = 0
        var interactionDisabled = false
    }

    private static let failInsteadOfAsking = "u_AuthUIF"

    private let state = Mutex(State())

    var held: State { state.withLock { $0 } }

    func refuse(_ status: OSStatus?) { state.withLock { $0.refusal = status } }

    private static func key(_ query: [String: Any]) -> String {
        "\(query[kSecAttrService as String] ?? "")|\(query[kSecAttrAccount as String] ?? "")"
    }

    func copyMatching(_ query: [String: Any], _ result: inout CFTypeRef?) -> OSStatus {
        let key = Self.key(query)
        let silent = query[kSecUseAuthenticationUI as String] as? String == Self.failInsteadOfAsking
        let (status, data): (OSStatus, Data?) = state.withLock { state in
            if silent { state.silentReads += 1 } else { state.dialogReads += 1 }
            if let refusal = state.refusal { return (refusal, nil) }
            guard let data = state.items[key] else { return (errSecItemNotFound, nil) }
            return (errSecSuccess, data)
        }
        result = data as CFTypeRef?
        return status
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        let key = Self.key(attributes)
        let data = attributes[kSecValueData as String] as? Data
        return state.withLock { state in
            guard state.items[key] == nil else { return errSecDuplicateItem }
            state.items[key] = data
            return errSecSuccess
        }
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        let key = Self.key(query)
        return state.withLock { state in
            if let refusal = state.refusal { return refusal }
            return state.items.removeValue(forKey: key) == nil ? errSecItemNotFound : errSecSuccess
        }
    }

    func disableInteraction() { state.withLock { $0.interactionDisabled = true } }
}

@Suite("The token in the Keychain")
struct TokenStoreTests {

    private let keychain = FakeKeychain()

    private func store(_ account: String = "user", allowsInteraction: Bool = false) -> KeychainTokenStore {
        KeychainTokenStore(
            service: "test.example.moodle", account: account, allowsInteraction: allowsInteraction, items: keychain)
    }

    @Test("A stored token is read back for its own account and for no other")
    func storesAndReads() throws {
        try store().writeToken(fakeToken)
        #expect(try store().readToken() == fakeToken)
        #expect(Array(keychain.held.items.keys) == ["test.example.moodle|user"])
        let error = #expect(throws: MoodleError.self) { try store("other").readToken() }
        #expect(error?.code == "TOKEN_MISSING")
    }

    @Test("Storing again deletes the old token, leaves another account's alone and keeps one item each")
    func replaces() throws {
        try store("other").writeToken("FAKEotherFAKEother0000")
        try store().writeToken("FAKEoldFAKEold0000")
        try store().writeToken(fakeToken)
        #expect(try store().readToken() == fakeToken)
        #expect(try store("other").readToken() == "FAKEotherFAKEother0000")
        #expect(keychain.held.items.count == 2)
    }

    @Test("A token the Keychain will not delete is reported and stays as it was")
    func refusedReplacement() throws {
        try store().writeToken("FAKEoldFAKEold0000")
        keychain.refuse(errSecInteractionNotAllowed)
        let error = #expect(throws: MoodleError.self) { try store().writeToken(fakeToken) }
        #expect(error == .keychainFailure(status: errSecInteractionNotAllowed))
        #expect(error?.message.contains(fakeToken) == false)
        keychain.refuse(nil)
        #expect(try store().readToken() == "FAKEoldFAKEold0000")
    }

    @Test("The server's read forbids every dialog, and only an interactive read allows one")
    func dialogs() throws {
        try store().writeToken(fakeToken)
        _ = try store(allowsInteraction: true).readToken()
        #expect(keychain.held.dialogReads == 1)
        #expect(!keychain.held.interactionDisabled)
        _ = try store().readToken()
        #expect(keychain.held.silentReads == 1)
        #expect(keychain.held.interactionDisabled)
    }

    @Test(
        "A refused read says whether the item needs trust or the Keychain failed",
        arguments: [
            (errSecInteractionNotAllowed, "TOKEN_NEEDS_TRUST"), (errSecAuthFailed, "TOKEN_NEEDS_TRUST"),
            (errSecUserCanceled, "TOKEN_NEEDS_TRUST"), (errSecNotAvailable, "KEYCHAIN_FAILURE"),
        ])
    func refusedReads(status: OSStatus, code: String) throws {
        try store().writeToken(fakeToken)
        keychain.refuse(status)
        let error = #expect(throws: MoodleError.self) { try store().readToken() }
        #expect(error?.code == code)
        #expect(error?.message.contains(fakeToken) == false)
    }
}
