import Foundation

public enum MoodleMCPServer {

    public static let name = "moodle-mcp"
    public static let version = "1.0.0"

    public static let instructions = """
        Reads one Moodle site through its web-service API, limited to an allow-list of courses confirmed by the \
        person. Nothing here writes to the site: no quiz attempt, submission, post, message, mark-as-read or \
        view record. The one thing any tool writes is a file saved into ~/Downloads by moodle_download_file.

        Start with moodle_status, and call it again whenever a tool fails. moodle_list_courses gives the course \
        ids the other tools take. A course outside the list is refused and never shown. Private conversations \
        belong to no course and are not limited by the list.

        Each date is an object with "iso" (ISO 8601 with the offset of this Mac's time zone) and "local" (the \
        same moment in words). Text fields come twice: plain text, and the original HTML in a field ending in \
        _html. File URLs never carry a token. Reading never marks anything as read.

        A result that does not hold everything says so in its first lines, with the arguments for the rest. \
        A TOKEN_INVALID error means Moodle refused the token: tell the person to run `\(MoodleTools.terminalCommand("login"))` in \
        Terminal.
        """

    public static func run(configurationURL: URL = Configuration.defaultURL) async throws(MoodleError) {
        let source = try SessionSource(configurationURL: configurationURL)
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: MoodleTools(source: source), log: CallLog(server: name).append))
    }

    public static func handler(tools: MoodleTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version, instructions: instructions,
            catalog: ToolCatalog.all(), tools: tools, log: log)
    }

    public static func makeSession(configuration: Configuration) -> MoodleSession {
        let store: any TokenStore
        if let account = configuration.account, !account.isEmpty, configuration.siteURL != nil {
            store = KeychainTokenStore(account: account)
        } else {
            store = UnconfiguredTokenStore()
        }
        let client = MoodleClient(
            siteURL: configuration.siteURL ?? Configuration.unconfiguredSite, tokenStore: store)
        return MoodleSession(client: client, scope: configuration.scope)
    }
}

struct UnconfiguredTokenStore: TokenStore {
    func readToken() throws(MoodleError) -> String {
        throw .configuration("No site or account is configured. Run `\(MoodleTools.terminalCommand("login"))` in Terminal first.")
    }
}
