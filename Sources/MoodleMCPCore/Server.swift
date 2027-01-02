import Foundation

public enum MoodleMCPServer {

    public static let name = "moodle-mcp"
    public static let version = "4.0.0"

    public static func run(configurationURL: URL = Configuration.defaultURL) async throws(MoodleError) {
        let source = try SessionSource(configurationURL: configurationURL)
        Diagnostics.started(version: version)
        await serveStandardStreams(
            handler: handler(tools: MoodleTools(source: source), log: CallLog(server: name).append))
    }

    public static func handler(tools: MoodleTools, log: @escaping @Sendable (String) -> Void) -> MCPHandler {
        MCPHandler(
            name: name, version: version,
            catalog: ToolCatalog.all(), tools: FolderChoosing(tools, server: name), log: log)
    }

    public static func makeSession(
        configuration: Configuration, keychain: any KeychainItems = SystemKeychainItems(),
        transport: any HTTPTransport = URLSessionTransport()
    ) -> MoodleSession {
        let store: any TokenStore
        if let account = configuration.account, !account.isEmpty, configuration.siteURL != nil {
            store = KeychainTokenStore(account: account, items: keychain)
        } else {
            store = UnconfiguredTokenStore()
        }
        let client = MoodleClient(
            siteURL: configuration.siteURL ?? Configuration.unconfiguredSite, tokenStore: store,
            transport: transport)
        return MoodleSession(client: client, scope: configuration.scope)
    }
}

struct UnconfiguredTokenStore: TokenStore {
    func readToken() throws(MoodleError) -> String {
        throw .configuration("No site or account is configured. Run `\(MoodleTools.terminalCommand("login"))` in Terminal first.")
    }
}
