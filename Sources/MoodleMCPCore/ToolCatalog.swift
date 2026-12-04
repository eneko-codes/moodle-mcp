import Foundation

/// The catalogue is the authorisation surface: a tool that is not listed here cannot be
/// called, and the name it is listed under is the label on the permission switch in
/// Claude Desktop.
///
/// Every tool but `moodle_download_file` only reads from Moodle, and that one writes only a local
/// file. There is deliberately no generic
/// "call a web-service function" tool: each tool names its functions in code.
public enum ToolCatalog {

    public static let statusName = "moodle_status"
    public static let coursesName = "moodle_list_courses"
    public static let courseContentsName = "moodle_list_course_contents"
    public static let fileDownloadName = "moodle_download_file"
    public static let assignmentsName = "moodle_list_assignments"
    public static let quizzesName = "moodle_list_quizzes"
    public static let eventsName = "moodle_list_events"
    public static let notificationsName = "moodle_list_notifications"
    public static let forumsName = "moodle_list_forums"
    public static let forumDiscussionsName = "moodle_list_forum_discussions"
    public static let discussionPostsName = "moodle_list_discussion_posts"
    public static let conversationsName = "moodle_list_conversations"
    public static let conversationGetName = "moodle_get_conversation"
    public static let gradesName = "moodle_get_grades"
    public static let profileName = "moodle_get_profile"

    // MARK: Bounds
    //
    // The schemas, the descriptions and the instructions quote these by interpolation, and
    // `BoundsTests` holds each to the tool standard. Every text field of an answer comes
    // twice, as plain text and as its HTML, so each size below counts both.

    /// Moodle's ids are `BIGINT(10)`. An id outside is refused, never moved, because the
    /// nearest allowed value would name something else.
    public static let identifierRange = 1...9_999_999_999

    public static let offsetRange = 0...1_000_000

    /// Each long text of a listing row, and its HTML beside it, is cut to this many
    /// characters, so a row's size does not grow with its texts.
    public static let clipWidth = 200

    /// The window on one item's long texts. Each text and its HTML get the same window, so
    /// the default is half a usual page and the maximum a quarter of the longest result;
    /// `ToolStandard.fitting` shrinks the window of an item with more texts than that.
    public static let maxCharactersRange = 1...(ToolStandard.longestResult / 4)
    public static let defaultMaxCharacters = ToolStandard.usualPage / 2

    // Pages. Each maximum is a number of rows with every long text at `clipWidth` that
    // fits the longest result, and each default makes an ordinary page about a usual page.
    public static let courseLimitRange = 1...200
    public static let defaultCourseLimit = 50
    public static let entryLimitRange = 1...15
    public static let defaultEntryLimit = 4
    /// Files shown under each module of a moodle_list_course_contents page; a folder can hold hundreds.
    public static let filesPerModule = 5
    /// The page of files of one module read by cmid, whose rows are small.
    public static let defaultFileLimit = entryLimitRange.upperBound
    public static let assignmentLimitRange = 1...15
    public static let defaultAssignmentLimit = 4
    public static let quizLimitRange = 1...15
    public static let defaultQuizLimit = 4
    /// Attempts shown under each quiz of a moodle_list_quizzes page.
    public static let attemptsPerQuiz = 5
    /// The page of attempts of one quiz read by quizid, whose rows are small.
    public static let defaultAttemptLimit = quizLimitRange.upperBound
    public static let eventLimitRange = 1...25
    public static let defaultEventLimit = 8
    public static let notificationLimitRange = 1...25
    public static let defaultNotificationLimit = 10
    public static let forumLimitRange = 1...50
    public static let defaultForumLimit = 12
    public static let discussionLimitRange = 1...25
    public static let defaultDiscussionLimit = 9
    public static let postLimitRange = 1...25
    public static let defaultPostLimit = 9
    public static let conversationLimitRange = 1...25
    public static let defaultConversationLimit = 10
    public static let messageLimitRange = 1...50
    public static let defaultMessageLimit = 13
    public static let gradeLimitRange = 1...25
    public static let defaultGradeLimit = 9
    public static let profileFieldLimitRange = 1...100
    public static let defaultProfileFieldLimit = 25

    // Time. Requests are paced 500 ms apart and each may take 30 s, and one more after a
    // transient failure.

    /// A call that has not answered by then is abandoned with an error, inside
    /// `ToolStandard.timeLimit`.
    public static let callTimeLimit = Duration.seconds(180)
    /// No request for another item starts after this much of a call has passed. One request
    /// started just before it, and its retry, end well before `callTimeLimit`.
    public static let workBudget = Duration.seconds(100)
    /// Moodle pages a search for one item, or a walk to an offset, reads before it stops.
    public static let scanRequests = 20
    /// Moodle's own largest page of action events.
    public static let eventsPerRequest = 50
    /// Conversations asked for at a time while moodle_get_conversation looks for one.
    public static let conversationsPerRequest = 100
    /// Messages asked for at a time while moodle_get_conversation looks for one by its id.
    public static let messagesPerRequest = 100
    /// Notifications asked for at a time while moodle_list_notifications looks for one by its id.
    public static let notificationsPerRequest = 50

    public static func all() -> [Tool] {
        [
            status, courses, courseContents, fileDownload, assignments, quizzes, events, notifications, forums,
            forumDiscussions, discussionPosts, conversations, conversationGet, grades, profile,
        ]
    }

    /// The argument names `tool` takes, from its schema: the only ones a call may pass.
    static func argumentNames(of tool: String) -> [String]? {
        guard let entry = all().first(where: { $0.name == tool }),
            case .object(let schema) = entry.inputSchema, case .object(let properties)? = schema["properties"]
        else { return nil }
        return Array(properties.keys)
    }

    /// Whether `tool` is marked as changing anything, read from its annotations rather than
    /// its name. An unknown name changes nothing, because nothing runs.
    static func writes(_ tool: String) -> Bool {
        all().first { $0.name == tool }?.annotations.readOnlyHint == false
    }

    // MARK: Schema helpers

    /// Every `type` is a single string, never a union: Claude Desktop's schema sanitiser
    /// drops a property whose `type` is an array.
    static func object(properties: [String: Value], required: [String] = []) -> Value {
        var schema: [String: Value] = ["type": .string("object"), "properties": .object(properties)]
        if !required.isEmpty { schema["required"] = .array(required.map { .string($0) }) }
        schema["additionalProperties"] = .bool(false)
        return .object(schema)
    }

    /// A `default` is advertised only where omitting the argument really means that value.
    static func integer(_ description: String, range: ClosedRange<Int>, default value: Int? = nil) -> Value {
        var schema: [String: Value] = [
            "type": .string("integer"), "description": .string(description),
            "minimum": .int(range.lowerBound), "maximum": .int(range.upperBound),
        ]
        if let value { schema["default"] = .int(value) }
        return .object(schema)
    }

    static func string(_ description: String) -> Value {
        .object(["type": .string("string"), "description": .string(description)])
    }

    static func identifier(_ description: String) -> Value { integer(description, range: identifierRange) }

    static let courseID = identifier("A course id from moodle_list_courses.")
    static let optionalCourseID = identifier("A course id from moodle_list_courses. Omit for every allowed course.")

    static func limit(_ things: String, range: ClosedRange<Int>, default value: Int) -> Value {
        integer("Maximum number of \(things) in one page.", range: range, default: value)
    }

    static let offset = integer(
        """
        Number of rows to skip. A result that does not hold every row says, in its first \
        lines, the offset to pass for the next page.
        """, range: offsetRange, default: 0)

    static func characterOffset(_ selector: String) -> Value {
        integer(
            """
            With \(selector): number of characters of each long text to skip. A result that \
            does not hold a text whole says, in its first lines, the value to pass for the rest.
            """, range: offsetRange, default: 0)
    }

    static func maxCharacters(_ selector: String) -> Value {
        integer(
            "With \(selector): the most characters of each long text to return.",
            range: maxCharactersRange, default: defaultMaxCharacters)
    }

    static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: true)

    // MARK: Tools

    static let status = Tool(
        name: statusName,
        title: "Moodle reachability",
        description: """
            Checks whether the stored token still works. It never returns the token.

            Returns whether the token works, the Moodle release, the user id and name the token belongs to, how many courses are allowed, and which of the web-service functions this server needs the site does not grant.
            """,
        inputSchema: object(properties: [:]),
        annotations: readOnly
    )

    static let courses = Tool(
        name: coursesName,
        title: "Allowed courses",
        description: """
            Lists the allowed courses, the ones confirmed for this server. No tool of this server shows a course outside that list.

            Returns \(defaultCourseLimit) courses to a page, in id order, each with its id, full name and short name.
            """,
        inputSchema: object(properties: [
            "limit": limit("courses", range: courseLimitRange, default: defaultCourseLimit),
            "offset": offset,
        ]),
        annotations: readOnly
    )

    static let courseContents = Tool(
        name: courseContentsName,
        title: "Course contents",
        description: """
            Reads the sections and modules of one allowed course, or one section with 'sectionid', or one module with 'cmid'. Reading does not record a view or change completion.

            Returns \(defaultEntryLimit) entries to a page, in course order: a section entry (number, name, visibility, summary), then a module entry for each of its modules (type, name, cmid, visibility, activity dates, your completion state, and its files with name, size, date and a URL that carries no token). A module shows at most \(filesPerModule) files and says how many it has; with 'cmid' it comes with all its files in Moodle's order, \(defaultFileLimit) to a page. Summaries and descriptions are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "cmid": identifier("Return this one module, with its description whole and every file."),
                "sectionid": identifier("Return this one section (its id, not its number), with its summary whole."),
                // No schema default: it is a different number with cmid.
                "limit": integer(
                    "Maximum number of entries in one page (default \(defaultEntryLimit)), or with cmid of files (default \(defaultFileLimit)).",
                    range: entryLimitRange),
                "offset": offset,
                "character_offset": characterOffset("cmid or sectionid"),
                "max_characters": maxCharacters("cmid or sectionid"),
            ], required: ["courseid"]),
        annotations: readOnly
    )

    static let fileDownload = Tool(
        name: fileDownloadName,
        title: "Download a course file",
        description: """
            Saves one file of an allowed course to ~/Downloads/moodle-mcp/<course short name>/. It writes nothing to Moodle and nowhere else on this Mac, and never overwrites: an identical file is reported as already present, and a different one gets a numbered name.

            Returns the file's path, size and SHA-256.

            Refuses a url that is not a file URL of a module of that course, as moodle_list_course_contents, moodle_list_assignments and moodle_list_discussion_posts give them.
            """,
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "url": string("The file URL exactly as another tool returned it."),
            ], required: ["courseid", "url"]),
        annotations: .init(readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: true)
    )

    static let assignments = Tool(
        name: assignmentsName,
        title: "Assignments",
        description: """
            Lists the assignments of one or every allowed course, or one assignment with 'assignmentid'. It makes one paced request for each assignment on the page, so a call starts no new one after \(workBudget.components.seconds) seconds and says it is partial. It never submits or saves anything.

            Returns \(defaultAssignmentLimit) assignments to a page, soonest due first (none last, then by id), each with opening, due, cut-off and grading dates, maximum grade, the introduction with its attachments, your submission's status and date, and your grade when there is one. Introductions and grade texts are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "assignmentid": identifier("Return this one assignment, with its texts whole."),
            "limit": limit("assignments", range: assignmentLimitRange, default: defaultAssignmentLimit),
            "offset": offset,
            "character_offset": characterOffset("assignmentid"),
            "max_characters": maxCharacters("assignmentid"),
        ]),
        annotations: readOnly
    )

    static let quizzes = Tool(
        name: quizzesName,
        title: "Quizzes",
        description: """
            Lists the quizzes of one or every allowed course, or one quiz with 'quizid'. It never reads questions or answers, and cannot start, open or review an attempt. It makes one paced request for each quiz on the page, so a call starts no new one after \(workBudget.components.seconds) seconds and says it is partial.

            Returns \(defaultQuizLimit) quizzes to a page, soonest closing first (none last, then by id), each with opening and closing dates, time limit, attempts allowed, maximum grade and your attempts (state, start, finish, grade), at most \(attemptsPerQuiz) per quiz with the count of all; with 'quizid', that quiz with all its attempts in attempt order, \(defaultAttemptLimit) to a page. Introductions are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "quizid": identifier("Return this one quiz, with its introduction whole and every attempt."),
            // No schema default: it is a different number with quizid.
            "limit": integer(
                "Maximum number of quizzes in one page (default \(defaultQuizLimit)), or with quizid of attempts (default \(defaultAttemptLimit)).",
                range: quizLimitRange),
            "offset": offset,
            "character_offset": characterOffset("quizid"),
            "max_characters": maxCharacters("quizid"),
        ]),
        annotations: readOnly
    )

    static let events = Tool(
        name: eventsName,
        title: "Upcoming action events",
        description: """
            Lists the calendar action events (deadlines, things to do) of the allowed courses, from now on with no end unless 'from_date' and 'to_date' bound them, both included. One date alone runs to the end, so 'to_date' alone starts at the earliest event; with neither, each call starts at its own now. Moodle gives no total. Reaching a page walks the events before it, at most \(scanRequests * eventsPerRequest) per call.

            Returns \(defaultEventLimit) events to a page, by date and then id, with descriptions cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(properties: [
            "from_date": string("Earliest date, inclusive. \(DateArgument.help) Omit for now, or with to_date for no start."),
            "to_date": string("Latest date, inclusive: a bare date includes that whole day. \(DateArgument.help) Omit for no end."),
            "eventid": identifier("Return this one event, with its description whole, searched within the dates."),
            "limit": limit("events", range: eventLimitRange, default: defaultEventLimit),
            "offset": offset,
            "character_offset": characterOffset("eventid"),
            "max_characters": maxCharacters("eventid"),
        ]),
        annotations: readOnly
    )

    static let notifications = Tool(
        name: notificationsName,
        title: "Notifications",
        description: """
            Lists your notifications that can be attributed to an allowed course. Reading does not mark them read. 'offset' counts every notification, shown or not.

            Returns \(defaultNotificationLimit) notifications to a page, newest first, each with subject, text, date, context URL and whether it is read, and how many of the page's notifications are not shown. Texts are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(properties: [
            "notificationid": identifier(
                "Return this one notification, with its text whole, searched from offset on: pass the offset of the page that listed it."),
            "limit": limit("notifications", range: notificationLimitRange, default: defaultNotificationLimit),
            "offset": offset,
            "character_offset": characterOffset("notificationid"),
            "max_characters": maxCharacters("notificationid"),
        ]),
        annotations: readOnly
    )

    static let forums = Tool(
        name: forumsName,
        title: "Forums",
        description: """
            Lists the forums of one or every allowed course.

            Returns \(defaultForumLimit) forums to a page, by course and then id, each with its id, type, number of discussions, unread posts and dates. Introductions are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "forumid": identifier("Return this one forum, with its introduction whole."),
            "limit": limit("forums", range: forumLimitRange, default: defaultForumLimit),
            "offset": offset,
            "character_offset": characterOffset("forumid"),
            "max_characters": maxCharacters("forumid"),
        ]),
        annotations: readOnly
    )

    static let forumDiscussions = Tool(
        name: forumDiscussionsName,
        title: "Forum discussions",
        description: """
            Lists the discussions of one forum. It cannot post. Moodle gives no total.

            Returns \(defaultDiscussionLimit) discussions to a page, pinned first and then by latest activity, each with discussionid, subject, author, dates, last poster, replies, unread count and the first message, cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(
            properties: [
                "forumid": identifier("A forum id from moodle_list_forums."),
                "limit": limit("discussions", range: discussionLimitRange, default: defaultDiscussionLimit),
                "offset": offset,
            ], required: ["forumid"]),
        annotations: readOnly
    )

    static let discussionPosts = Tool(
        name: discussionPostsName,
        title: "Discussion posts",
        description: """
            Lists the posts of one discussion. It does not mark posts read and cannot reply.

            Returns \(defaultPostLimit) posts to a page, oldest first (then by id), each with author, date, parent, message and attachments. Messages are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(
            properties: [
                "discussionid": identifier("A discussionid from moodle_list_forum_discussions."),
                "postid": identifier("Return this one post of the discussion, with its message whole."),
                "limit": limit("posts", range: postLimitRange, default: defaultPostLimit),
                "offset": offset,
                "character_offset": characterOffset("postid"),
                "max_characters": maxCharacters("postid"),
            ],
            required: ["discussionid"]),
        annotations: readOnly
    )

    static let conversations = Tool(
        name: conversationsName,
        title: "Message conversations",
        description: """
            Lists your message conversations, except the group conversations of courses outside the allowed list. It cannot send. 'offset' counts every conversation, shown or not.

            Returns \(defaultConversationLimit) conversations to a page, most recent first, each with its members, its unread count and its last message, and how many of the page's conversations are not shown. The last message is cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(properties: [
            "limit": limit("conversations", range: conversationLimitRange, default: defaultConversationLimit),
            "offset": offset,
        ]),
        annotations: readOnly
    )

    static let conversationGet = Tool(
        name: conversationGetName,
        title: "Conversation messages",
        description: """
            Reads the messages of one conversation, which is searched for among the most recent conversations, as many as \(workBudget.components.seconds) seconds allow. It does not mark messages read and cannot send. Moodle gives no total.

            Returns \(defaultMessageLimit) messages to a page, newest first, each with sender, date and text. Texts are cut to \(clipWidth) characters, as plain text and as HTML.

            Refuses a conversation that moodle_list_conversations does not show.
            """,
        inputSchema: object(
            properties: [
                "conversationid": identifier("An id from moodle_list_conversations."),
                "messageid": identifier(
                    "Return this one message, with its text whole, searched from offset on: pass the offset of the page that listed it."),
                "limit": limit("messages", range: messageLimitRange, default: defaultMessageLimit),
                "offset": offset,
                "character_offset": characterOffset("messageid"),
                "max_characters": maxCharacters("messageid"),
            ], required: ["conversationid"]),
        annotations: readOnly
    )

    static let grades = Tool(
        name: gradesName,
        title: "Grades",
        description: """
            Reads your grade items in one allowed course.

            Returns \(defaultGradeLimit) grade items to a page, in grade book order, each with name, type, grade, range, percentage, weight, feedback and dates. Feedback texts are cut to \(clipWidth) characters, as plain text and as HTML.
            """,
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "itemid": identifier("Return this one grade item, with its feedback whole."),
                "limit": limit("grade items", range: gradeLimitRange, default: defaultGradeLimit),
                "offset": offset,
                "character_offset": characterOffset("itemid"),
                "max_characters": maxCharacters("itemid"),
            ], required: ["courseid"]),
        annotations: readOnly
    )

    static let profile = Tool(
        name: profileName,
        title: "Profile fields",
        description: """
            Reads your city and your custom profile fields (for example the exam venue), or one field with 'shortname'. Nothing else of the profile is read.

            Returns \(defaultProfileFieldLimit) fields to a page, in Moodle's order, with values cut to \(clipWidth) characters; with 'shortname', that field in a window of \(defaultMaxCharacters) characters.
            """,
        inputSchema: object(properties: [
            "shortname": string("Return this one custom field, by its shortname, with its value whole."),
            "limit": limit("custom fields", range: profileFieldLimitRange, default: defaultProfileFieldLimit),
            "offset": offset,
            "character_offset": characterOffset("shortname"),
            "max_characters": maxCharacters("shortname"),
        ]),
        annotations: readOnly
    )
}
