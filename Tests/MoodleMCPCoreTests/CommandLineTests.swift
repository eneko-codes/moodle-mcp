import Foundation
import Security
import Synchronization
import Testing

@testable import MoodleMCPCore

final class FakeTerminal: Sendable {
    private let lines = Mutex<[String]>([])
    private let answers: Mutex<[String]>
    private let password: String?

    init(answers: [String] = [], password: String? = nil) {
        self.answers = Mutex(answers)
        self.password = password
    }

    var shown: String { lines.withLock { $0.joined(separator: "\n") } }

    func surroundings(_ keychain: FakeKeychain, _ transport: FakeTransport) -> CommandLineInterface.Surroundings {
        CommandLineInterface.Surroundings(
            keychain: keychain, transport: transport,
            readLine: { prompt in
                self.show(prompt)
                return self.answers.withLock { $0.isEmpty ? nil : $0.removeFirst() }
            },
            readSecret: { prompt in
                self.show(prompt)
                return self.password
            },
            say: { self.show($0) })
    }

    private func show(_ line: String) { lines.withLock { $0.append(line) } }
}

@Suite("The commands run in Terminal")
struct CommandLineTests {

    private static let password = "FAKEpasswordFAKE"
    private static let itemKey = "\(Configuration.keychainService)|user"

    private let keychain = FakeKeychain()
    private let settings = scratchFolder().appendingPathComponent("config.json")

    private func removeSettings() { try? FileManager.default.removeItem(at: settings.deletingLastPathComponent()) }

    private func transport(login: String) throws -> FakeTransport {
        FakeTransport([
            "token.php": [json(login)],
            "core_webservice_get_site_info": [.body(try fixture("site-info"))],
            "core_enrol_get_users_courses": [.body(try fixture("users-courses"))],
        ])
    }

    private func storeToken(_ token: String = fakeToken) throws {
        try KeychainTokenStore(account: "user", items: keychain).writeToken(token)
    }

    private func stored() -> String? { keychain.held.items[Self.itemKey].map { String(decoding: $0, as: UTF8.self) } }

    @Test("login sends the password once, stores the token and shows or saves neither")
    func login() async throws {
        defer { removeSettings() }
        try storeToken("FAKEoldFAKEold0000")
        let terminal = FakeTerminal(answers: ["https://moodle.example.test/", "user"], password: Self.password)
        let transport = try transport(login: #"{"token":"\#(fakeToken)","privatetoken":"FAKEprivate"}"#)
        try await CommandLineInterface.login(
            account: nil, configurationURL: settings, surroundings: terminal.surroundings(keychain, transport))

        #expect(stored() == fakeToken)
        #expect(keychain.held.items.count == 1)
        let sent = await transport.sent
        #expect(sent.map(\.url.lastPathComponent) == ["token.php", "server.php"])
        #expect(sent.filter { $0.fields.values.contains(Self.password) }.count == 1)
        #expect(sent.last?.fields["wstoken"] == fakeToken)
        #expect(keychain.held.silentReads == 1)

        let saved = try Configuration.load(from: settings)
        #expect(saved == Configuration(siteURL: testSite, account: "user"))
        let written = try String(contentsOf: settings, encoding: .utf8)
        for secret in [fakeToken, "FAKEprivate", Self.password] {
            #expect(!terminal.shown.contains(secret))
            #expect(!written.contains(secret))
        }
        #expect(terminal.shown.contains("Silent read works"))
    }

    @Test("A refused login leaves the stored token and the settings as they were")
    func refusedLogin() async throws {
        defer { removeSettings() }
        try storeToken()
        let before = Configuration(siteURL: testSite, account: "user", allowedCourseIDs: [9001])
        try before.save(to: settings)
        let terminal = FakeTerminal(answers: ["other"], password: Self.password)
        let transport = try transport(login: #"{"error":"Invalid login","errorcode":"invalidlogin"}"#)
        let error = await #expect(throws: MoodleError.self) {
            try await CommandLineInterface.login(
                account: nil, configurationURL: settings, surroundings: terminal.surroundings(keychain, transport))
        }
        #expect(error?.message.contains("Invalid login") == true)
        #expect(error?.message.contains(Self.password) == false)
        #expect(stored() == fakeToken)
        #expect(keychain.held.items.count == 1)
        #expect(try Configuration.load(from: settings) == before)
        #expect(await transport.sent.count == 1)
    }

    @Test("login without a password sends nothing", arguments: [nil, ""])
    func loginWithoutPassword(password: String?) async throws {
        defer { removeSettings() }
        let transport = try transport(login: #"{"token":"\#(fakeToken)"}"#)
        let terminal = FakeTerminal(answers: ["https://moodle.example.test"], password: password)
        let error = await #expect(throws: MoodleError.self) {
            try await CommandLineInterface.login(
                account: "user", configurationURL: settings, surroundings: terminal.surroundings(keychain, transport))
        }
        #expect(error?.code == MoodleError.missingArgument("password").code)
        #expect(await transport.sent.isEmpty)
        #expect(keychain.held.items.isEmpty)
    }

    @Test("import-token rewrites the item with the same token, keeps the settings and never shows it")
    func importToken() async throws {
        defer { removeSettings() }
        try storeToken(fakeToken + "\n")
        try Configuration(siteURL: testSite, account: "old", allowedCourseIDs: [9001]).save(to: settings)
        let terminal = FakeTerminal()
        try await CommandLineInterface.importToken(
            account: "user", configurationURL: settings,
            surroundings: terminal.surroundings(keychain, try standardTransport()))
        #expect(stored() == fakeToken)
        #expect(keychain.held.dialogReads == 1)
        #expect(keychain.held.silentReads == 1)
        #expect(
            try Configuration.load(from: settings)
                == Configuration(siteURL: testSite, account: "user", allowedCourseIDs: [9001]))
        #expect(terminal.shown.contains("Item rewritten"))
        #expect(!terminal.shown.contains(fakeToken))
    }

    @Test("import-token with no stored item says so and saves nothing")
    func importMissingToken() async throws {
        defer { removeSettings() }
        let transport = try standardTransport()
        let error = await #expect(throws: MoodleError.self) {
            try await CommandLineInterface.importToken(
                account: "user", configurationURL: settings,
                surroundings: FakeTerminal().surroundings(keychain, transport))
        }
        #expect(error?.code == "TOKEN_MISSING")
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        #expect(keychain.held.items.isEmpty)
    }

    @Test("selftest reads with no dialog, lists only the allowed courses and never shows the token")
    func selftest() async throws {
        defer { removeSettings() }
        try storeToken()
        try Configuration(siteURL: testSite, account: "user", allowedCourseIDs: [9001]).save(to: settings)
        let terminal = FakeTerminal()
        try await CommandLineInterface.selftest(
            discover: false, configurationURL: settings,
            surroundings: terminal.surroundings(keychain, try standardTransport()))
        #expect(terminal.shown.contains("Example Module A"))
        #expect(!terminal.shown.contains("Unrelated Secret Course"))
        #expect(!terminal.shown.contains(fakeToken))
        #expect(keychain.held.dialogReads == 0)
        #expect(keychain.held.silentReads > 0)
    }

    @Test("selftest --discover saves the category's courses only after a yes", arguments: ["y", "n", ""])
    func discover(answer: String) async throws {
        defer { removeSettings() }
        try storeToken()
        let before = Configuration(siteURL: testSite, account: "user", allowedCourseIDs: [9100])
        try before.save(to: settings)
        let terminal = FakeTerminal(answers: [answer])
        try await CommandLineInterface.selftest(
            discover: true, category: 50, configurationURL: settings,
            surroundings: terminal.surroundings(keychain, try standardTransport()))
        let confirmed = Configuration(
            siteURL: testSite, account: "user", allowedCourseIDs: [9001, 9002], discoverCategoryID: 50)
        #expect(try Configuration.load(from: settings) == (answer == "y" ? confirmed : before))
        #expect(!terminal.shown.contains(fakeToken))
    }

    @Test("selftest before the first login sends nothing and names the command to run")
    func selftestUnconfigured() async throws {
        let transport = try standardTransport()
        let error = await #expect(throws: MoodleError.self) {
            try await CommandLineInterface.selftest(
                discover: false, configurationURL: settings,
                surroundings: FakeTerminal().surroundings(keychain, transport))
        }
        #expect(error?.message.contains("No site or account is configured. Run") == true)
        #expect(await transport.sent.isEmpty)
    }

    @Test(
        "A flag without its value or with a wrong one is refused",
        arguments: [
            ["login", "--account"], ["import-token", "--account"], ["selftest", "--discover", "--category"],
            ["selftest", "--category", "abc"], ["selftest", "--category", "0"],
        ])
    func badFlags(arguments: [String]) {
        #expect(throws: MoodleError.self) { try CommandLineInterface.parse(arguments) }
    }
}
