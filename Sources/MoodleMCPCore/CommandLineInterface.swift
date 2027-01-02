import Darwin
import Foundation

public enum CommandLineInterface {

    public enum Command: Equatable {
        case serve
        case selftest(discover: Bool, category: Int?)
        case login(account: String?)
        case importToken(account: String?)
        case help
    }

    public struct Surroundings: Sendable {
        let keychain: any KeychainItems
        let transport: any HTTPTransport
        let readLine: @Sendable (_ prompt: String) -> String?
        let readSecret: @Sendable (_ prompt: String) -> String?
        let say: @Sendable (_ line: String) -> Void

        public static var terminal: Surroundings {
            Surroundings(
                keychain: SystemKeychainItems(), transport: URLSessionTransport(),
                readLine: { CommandLineInterface.readLine(prompt: $0) },
                readSecret: { CommandLineInterface.readSecret(prompt: $0) }, say: { print($0) })
        }

        func confirm(_ question: String) -> Bool {
            let answer = readLine("\(question) [y/N] ")?.lowercased()
            return answer == "y" || answer == "yes"
        }

        func session(_ configuration: Configuration) -> MoodleSession {
            MoodleMCPServer.makeSession(configuration: configuration, keychain: keychain, transport: transport)
        }

        func interactiveStore(account: String) -> KeychainTokenStore {
            KeychainTokenStore(account: account, allowsInteraction: true, items: keychain)
        }
    }

    public static func parse(_ arguments: [String]) throws(MoodleError) -> Command {
        guard let first = arguments.first else { return .serve }
        let rest = Array(arguments.dropFirst())
        func value(_ flag: String) throws(MoodleError) -> String? {
            guard let index = rest.firstIndex(of: flag) else { return nil }
            guard index + 1 < rest.count else { throw .missingArgument(flag) }
            return rest[index + 1]
        }
        func account() throws(MoodleError) -> String? { try value("--account") }
        func category() throws(MoodleError) -> Int? {
            guard let text = try value("--category") else { return nil }
            guard let id = Int(text), id > 0 else { throw .badArgument(name: "--category", reason: "expected a category id.") }
            return id
        }
        switch first {
        case "serve": return .serve
        case "selftest": return .selftest(discover: rest.contains("--discover"), category: try category())
        case "login": return .login(account: try account())
        case "import-token": return .importToken(account: try account())
        case "help", "--help", "-h": return .help
        default: throw .badArgument(name: "command", reason: "unknown command '\(first)'. Try `moodle-mcp help`.")
        }
    }

    public static let usage = """
        moodle-mcp [serve]         run the MCP server on stdio (what Claude starts)
        moodle-mcp selftest        check the token without any dialog; print release, user id, allowed courses
        moodle-mcp selftest --discover [--category ID]
                                   propose your courses in that category and, once confirmed, save them as the allowed list;
                                   --category can be left out once a category has been saved
        moodle-mcp login [--account NAME]
                                   ask for the site (first time), username and password without echo; store the token
        moodle-mcp import-token [--account NAME]
                                   rewrite an existing Keychain item so this program is its trusted application
        moodle-mcp help            show this text
        """

    public static func selftest(
        discover: Bool, category: Int? = nil, configurationURL: URL = Configuration.defaultURL,
        surroundings: Surroundings = .terminal
    ) async throws(MoodleError) {
        var configuration = try Configuration.load(from: configurationURL)
        guard configuration.siteURL != nil, configuration.account?.isEmpty == false else {
            throw .configuration("No site or account is configured. Run `\(MoodleTools.terminalCommand("login"))` first.")
        }
        let session = surroundings.session(configuration)
        let info = try await session.siteInfo()
        surroundings.say("Moodle release: \(info.release ?? "unknown")")
        surroundings.say("User id: \(info.userid)")
        let missing = info.missingFunctions
        surroundings.say(missing.isEmpty ? "Functions: all granted" : "Functions not granted: \(missing.joined(separator: ", "))")

        if discover {
            guard let categoryID = category ?? configuration.discoverCategoryID else {
                throw .missingArgument("--category")
            }
            let candidates = try await session.courses(inCategory: categoryID)
            surroundings.say("\nCourses in category \(categoryID):")
            for course in candidates { surroundings.say("  \(course.id)\t\(course.fullname ?? course.shortname ?? "")") }
            guard !candidates.isEmpty else {
                surroundings.say("None. Nothing saved.")
                return
            }
            guard surroundings.confirm("Save these \(candidates.count) courses as the allowed list?") else {
                surroundings.say("Nothing saved.")
                return
            }
            configuration.allowedCourseIDs = candidates.map(\.id)
            configuration.discoverCategoryID = categoryID
            try configuration.save(to: configurationURL)
            surroundings.say("Saved to \(configurationURL.path).")
            return
        }

        guard !configuration.allowedCourseIDs.isEmpty else {
            surroundings.say("Allowed courses: none yet — run `moodle-mcp selftest --discover`.")
            return
        }
        let tools = MoodleTools(session: session)
        surroundings.say("\nAllowed courses (\(ToolCatalog.coursesName)):")
        surroundings.say(try await tools.run(ToolCatalog.coursesName, Arguments(nil)).text)
    }

    public static func login(
        account: String?, configurationURL: URL = Configuration.defaultURL, surroundings: Surroundings = .terminal
    ) async throws(MoodleError) {
        var configuration = try Configuration.load(from: configurationURL)
        let site: URL
        if let configured = configuration.siteURL {
            site = configured
        } else {
            site = try Configuration.parseSiteURL(surroundings.readLine("Moodle site (https://…): ") ?? "")
        }
        let proposed = account ?? configuration.account
        let entered = surroundings.readLine(proposed.map { "Moodle username [\($0)]: " } ?? "Moodle username: ")
        guard let username = (entered?.isEmpty == false ? entered : proposed), !username.isEmpty else {
            throw .missingArgument("username")
        }
        guard let password = surroundings.readSecret("Password (not shown, not stored): "), !password.isEmpty else {
            throw .missingArgument("password")
        }
        let loginClient = MoodleClient(siteURL: site, tokenStore: NoTokenStore(), transport: surroundings.transport)
        let token = try await loginClient.requestToken(username: username, password: password)
        try surroundings.interactiveStore(account: username).writeToken(token)
        configuration.account = username
        configuration.siteURL = site
        try configuration.save(to: configurationURL)
        surroundings.say("Token stored in the login keychain (service \(Configuration.keychainService)).")
        try await verifySilentRead(configuration: configuration, surroundings: surroundings)
    }

    public static func importToken(
        account: String?, configurationURL: URL = Configuration.defaultURL, surroundings: Surroundings = .terminal
    ) async throws(MoodleError) {
        var configuration = try Configuration.load(from: configurationURL)
        guard let username = account ?? configuration.account, !username.isEmpty else {
            throw .missingArgument("--account")
        }
        surroundings.say("macOS may ask for the login keychain password to let moodle-mcp read the existing item once.")
        let token = try surroundings.interactiveStore(account: username).readToken()
        try surroundings.interactiveStore(account: username).writeToken(token)
        configuration.account = username
        try configuration.save(to: configurationURL)
        surroundings.say("Item rewritten by this program.")
        try await verifySilentRead(configuration: configuration, surroundings: surroundings)
    }

    private static func verifySilentRead(
        configuration: Configuration, surroundings: Surroundings
    ) async throws(MoodleError) {
        let session = surroundings.session(configuration)
        let info = try await session.siteInfo()
        surroundings.say("Silent read works; the token answers for user id \(info.userid).")
    }

    private static func readLine(prompt: String) -> String? {
        print(prompt, terminator: "")
        fflush(stdout)
        return Swift.readLine()?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func readSecret(prompt: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 1024)
        defer { _ = buffer.withUnsafeMutableBytes { memset_s($0.baseAddress, $0.count, 0, $0.count) } }
        guard readpassphrase(prompt, &buffer, buffer.count, RPP_REQUIRE_TTY) != nil else { return nil }
        let length = buffer.firstIndex(of: 0) ?? buffer.count
        return String(decoding: buffer[..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

struct NoTokenStore: TokenStore {
    func readToken() throws(MoodleError) -> String { throw .tokenMissing }
}
