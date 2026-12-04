import Foundation

public enum MoodleMCPServer {

    public static let name = "moodle-mcp"
    public static let version = "1.0.0"

    /// Returned from `initialize`: what per-tool descriptions cannot say once.
    public static let instructions = """
        Read-only access to one Moodle site through its web-service API, limited to an \
        allow-list of courses confirmed by the person.

        NOTHING HERE WRITES. No tool can start, open or review a quiz attempt, see quiz \
        questions or answers, submit or upload anything, post to a forum, send a message, \
        mark anything as read, or record a view or a completion. The web-service functions \
        are a fixed list in code and there is no generic call tool. Messages to teachers \
        are sent by the person from the site itself.

        Only the allowed courses exist for this server. A courseid outside the list is \
        refused, and answers that can mention other courses are filtered before they are \
        returned — other courses are never shown, not even their names.

        Dates are Europe/Madrid: each is an object with "iso" (ISO 8601 with offset) and \
        "fecha_local" (dd/mm/aaaa HH:mm, 24-hour). null means Moodle has no date for it.

        Text fields come twice: plain text with links kept as "text (url)", and the \
        original HTML in a field ending in _html. File URLs never carry a token.

        Every listing returns one page in a stated order. When a result does not hold \
        everything, its first lines say so in plain words, before the JSON, with the exact \
        arguments for the rest: limit and offset for the next page, character_offset and \
        max_characters for the rest of a text. A long text (summary, introduction, \
        message, feedback) is clipped to \(ToolCatalog.clipWidth) characters in a listing; \
        the notice names the id argument that reads that one item in full. moodle_list_events \
        takes from_date and to_date, both inclusive. An argument a tool does not list is \
        refused.

        Workflow: moodle_status first, and whenever a tool fails; moodle_list_courses for the \
        course ids the other tools take. moodle_list_course_contents for a course's materials, then \
        moodle_download_file with a file's url to save it under ~/Downloads/moodle-mcp/<course>/ \
        — the only thing any tool writes, and only on this Mac. moodle_list_assignments and \
        moodle_list_quizzes for deadlines, submission state and grades; moodle_list_events for what is \
        due between two dates; moodle_get_grades for the grade book. moodle_list_forums, then \
        moodle_list_forum_discussions, then moodle_list_discussion_posts; moodle_list_conversations, then \
        moodle_get_conversation (MESSAGING_DISABLED means the site has internal messaging \
        off, so there is nothing to read there; an internal mail plugin such as \
        local_mail is not reachable at all, because its functions are not in the mobile \
        web service the token belongs to); moodle_list_notifications. Reading never marks anything as read. \
        moodle_get_profile gives only custom profile fields and the city.

        Requests to Moodle are paced. moodle_list_assignments and moodle_list_quizzes make one request \
        per item on the page, and they and moodle_list_events stop starting new ones after \
        \(ToolCatalog.workBudget.components.seconds) seconds with a notice that the result \
        is partial; pass a courseid when one course is enough. A call that has not \
        answered after \(ToolCatalog.callTimeLimit.components.seconds) seconds is \
        abandoned with a TIMED_OUT error.

        An error starting with TOKEN_INVALIDO means Moodle refused the token: it expired, \
        was revoked, or its service lacks access to a function. Tell the person to run \
        `moodle-mcp login` in Terminal. If it persists after a new login, moodle_status \
        lists any needed function the site does not grant, which only the site's \
        administrators can change.
        """

    public static func run(configuration: Configuration) async {
        let session = makeSession(configuration: configuration)
        Diagnostics.started(version: version)
        await serveStandardStreams(handler: handler(tools: MoodleTools(session: session)))
    }

    public static func handler(tools: MoodleTools) -> MCPHandler {
        MCPHandler(
            name: name, version: version, instructions: instructions,
            catalog: ToolCatalog.all(), tools: tools)
    }

    /// Reads the token with dialogs forbidden, as the server and `selftest` must.
    public static func makeSession(configuration: Configuration) -> MoodleSession {
        let store: any TokenStore
        if let account = configuration.account, !account.isEmpty, configuration.siteURL != nil {
            store = KeychainTokenStore(account: account)
        } else {
            // The server still starts, so moodle_status can say what is missing.
            store = UnconfiguredTokenStore()
        }
        let client = MoodleClient(
            siteURL: configuration.siteURL ?? Configuration.unconfiguredSite, tokenStore: store)
        return MoodleSession(client: client, scope: configuration.scope)
    }
}

/// Stands in when no account is configured: every read explains the fix.
struct UnconfiguredTokenStore: TokenStore {
    func readToken() throws(MoodleError) -> String {
        throw .configuration("No site or account is configured. Run `moodle-mcp login` in Terminal first.")
    }
}
