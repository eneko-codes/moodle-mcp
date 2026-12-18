import Foundation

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

    public static let identifierRange = 1...9_999_999_999

    public static let offsetRange = 0...1_000_000

    public static let clipWidth = 200

    public static let maxCharactersRange = 1...(ToolStandard.longestResult / 4)
    public static let defaultMaxCharacters = ToolStandard.usualPage / 2

    public static let courseLimitRange = 1...200
    public static let defaultCourseLimit = 50
    public static let entryLimitRange = 1...15
    public static let defaultEntryLimit = 4
    public static let filesPerModule = 5
    public static let defaultFileLimit = entryLimitRange.upperBound
    public static let assignmentLimitRange = 1...15
    public static let defaultAssignmentLimit = 3
    public static let quizLimitRange = 1...15
    public static let defaultQuizLimit = 4
    public static let attemptsPerQuiz = 5
    public static let defaultAttemptLimit = quizLimitRange.upperBound
    public static let eventLimitRange = 1...25
    public static let defaultEventLimit = 8
    public static let notificationLimitRange = 1...25
    public static let defaultNotificationLimit = 9
    public static let forumLimitRange = 1...50
    public static let defaultForumLimit = 12
    public static let discussionLimitRange = 1...25
    public static let defaultDiscussionLimit = 9
    public static let postLimitRange = 1...25
    public static let defaultPostLimit = 8
    public static let conversationLimitRange = 1...25
    public static let defaultConversationLimit = 10
    public static let messageLimitRange = 1...50
    public static let defaultMessageLimit = 13
    public static let gradeLimitRange = 1...25
    public static let defaultGradeLimit = 9
    public static let profileFieldLimitRange = 1...100
    public static let defaultProfileFieldLimit = 25

    public static let callTimeLimit = Duration.seconds(180)
    public static let workBudget = Duration.seconds(100)
    public static let scanRequests = 20
    public static let eventsPerRequest = 50
    public static let conversationsPerRequest = 100
    public static let messagesPerRequest = 100
    public static let notificationsPerRequest = 50

    static let dateMeaning =
        "A date is an object with iso (ISO 8601, in this Mac's time zone, with its offset) and local (the same moment in words), or null when Moodle has none."

    public static func all() -> [Tool] {
        [
            status, courses, courseContents, fileDownload, assignments, quizzes, events, notifications, forums,
            forumDiscussions, discussionPosts, conversations, conversationGet, grades, profile,
        ]
    }

    static func argumentNames(of tool: String) -> [String]? {
        guard let entry = all().first(where: { $0.name == tool }),
            case .object(let schema) = entry.inputSchema, case .object(let properties)? = schema["properties"]
        else { return nil }
        return Array(properties.keys)
    }

    static func writes(_ tool: String) -> Bool {
        all().first { $0.name == tool }?.annotations.readOnlyHint == false
    }

    static func object(properties: [String: Value], required: [String] = []) -> Value {
        var schema: [String: Value] = ["type": .string("object"), "properties": .object(properties)]
        if !required.isEmpty { schema["required"] = .array(required.map { .string($0) }) }
        schema["additionalProperties"] = .bool(false)
        return .object(schema)
    }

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

    static func offsetCountingEvery(_ things: String) -> Value {
        integer(
            "Number of \(things) to skip, counting every one, shown or not. A result that does not hold every row says, in its first lines, the offset to pass for the next page.",
            range: offsetRange, default: 0)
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

    static let status = Tool(
        name: statusName,
        title: "Moodle reachability",
        description: """
            Checks whether the stored token still works with one request to the Moodle site (core_webservice_get_site_info). It never returns the token.

            Returns a JSON object: server and server_version, binary_path, site (its address), token_valid, error (the reason when the token does not work), moodle_release, userid and name (of the person the token belongs to), allowed_course_count, and missing_functions, the web-service functions this server needs that the site does not grant.
            """,
        inputSchema: object(properties: [:]),
        annotations: readOnly, effect: .read, on: "site"
    )

    static let courses = Tool(
        name: coursesName,
        title: "Allowed courses",
        description: """
            Lists the allowed courses, the ones confirmed for this server, from the person's enrolments on the site. No tool of this server shows a course outside that list.

            Returns \(defaultCourseLimit) courses to a page, in id order, each with its id, full name and short name.
            """,
        inputSchema: object(properties: [
            "limit": limit("courses", range: courseLimitRange, default: defaultCourseLimit),
            "offset": offset,
        ]),
        annotations: readOnly, effect: .read, on: "course"
    )

    static let courseContents = Tool(
        name: courseContentsName,
        title: "Course contents",
        description: """
            Reads the sections and modules of one allowed course, or one section with 'sectionid', or one module with 'cmid'. Reading does not record a view or change completion.

            Returns \(defaultEntryLimit) entries to a page, in course order, under course (id and full name). A section entry holds kind ("section"), id, section (its number), name, visible, module_count and summary. A module entry holds kind ("module"), id (the cmid), section, instance, type, name, visible, available_to_you, url, dates (label and date), description, completion (state, completed_at, automatic), file_count and files (kind, filename, size_bytes, modified, mimetype and a url that carries no token). A module shows at most \(filesPerModule) files; with 'cmid' it comes with all its files in Moodle's order, \(defaultFileLimit) to a page. Summaries and descriptions are cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "cmid": identifier("Return this one module, with its description whole and every file. The id of a module entry (its id) from moodle_list_course_contents."),
                "sectionid": identifier("Return this one section, with its summary whole. The id of a section entry (its id, not its number) from moodle_list_course_contents."),
                "limit": integer(
                    "Maximum number of entries in one page (default \(defaultEntryLimit)), or with cmid of files (default \(defaultFileLimit)).",
                    range: entryLimitRange),
                "offset": offset,
                "character_offset": characterOffset("cmid or sectionid"),
                "max_characters": maxCharacters("cmid or sectionid"),
            ], required: ["courseid"]),
        annotations: readOnly, effect: .read, on: "course module"
    )

    static let fileDownload = Tool(
        name: fileDownloadName,
        title: "Download a course file",
        description: """
            Saves one file of an allowed course straight into ~/Downloads under its own name, with a number added before the extension when that name is taken ("Notes 2.pdf"). It never overwrites a file and writes nothing to Moodle. The file stays in ~/Downloads until it is deleted there. While it downloads, a hidden temporary file is made in ~/Downloads and removed when the call ends.

            Returns a JSON object: course (id and full name), name (the name the file was saved under), path (its full path), size_bytes and sha256.

            Refuses a url that is not a file URL of a module of that course, as moodle_list_course_contents, moodle_list_assignments and moodle_list_discussion_posts give them.
            """,
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "url": string("The url of a file exactly as moodle_list_course_contents, moodle_list_assignments or moodle_list_discussion_posts returned it."),
            ], required: ["courseid", "url"]),
        annotations: .init(readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true),
        effect: .create, on: "file",
        unconfirmedBecause:
            "Creates one new file in Downloads under its own name, numbered when that name is taken: nothing is overwritten and nothing on the site changes."
    )

    static let assignments = Tool(
        name: assignmentsName,
        title: "Assignments",
        description: """
            Lists the assignments of one or every allowed course, or one assignment with 'assignmentid'. It makes one paced request for each assignment on the page, so a call starts no new one after \(workBudget.components.seconds) seconds and says it is partial. It never submits or saves anything.

            Returns \(defaultAssignmentLimit) assignments to a page, soonest due first (none last, then by id), each with id, cmid, courseid and course (its full name), name, opening, due, cut-off and grading dates, maximum grade, the introduction with its attachments, your submission's status and date, and your grade when there is one. Introductions and grade texts are cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "assignmentid": identifier("Return this one assignment, with its texts whole. The id of an assignment from moodle_list_assignments."),
            "limit": limit("assignments", range: assignmentLimitRange, default: defaultAssignmentLimit),
            "offset": offset,
            "character_offset": characterOffset("assignmentid"),
            "max_characters": maxCharacters("assignmentid"),
        ]),
        annotations: readOnly, effect: .read, on: "assignment"
    )

    static let quizzes = Tool(
        name: quizzesName,
        title: "Quizzes",
        description: """
            Lists the quizzes of one or every allowed course, or one quiz with 'quizid'. It never reads questions or answers, and cannot start, open or review an attempt. It makes one paced request for each quiz on the page, so a call starts no new one after \(workBudget.components.seconds) seconds and says it is partial.

            Returns \(defaultQuizLimit) quizzes to a page, soonest closing first (none last, then by id), each with id, cmid, courseid and course (its full name), name, opening and closing dates, time limit, attempts allowed, maximum grade and your attempts (state, start, finish, grade), at most \(attemptsPerQuiz) per quiz with the count of all; with 'quizid', that quiz with all its attempts in attempt order, \(defaultAttemptLimit) to a page. Introductions are cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "quizid": identifier("Return this one quiz, with its introduction whole and every attempt. The id of a quiz from moodle_list_quizzes."),
            "limit": integer(
                "Maximum number of quizzes in one page (default \(defaultQuizLimit)), or with quizid of attempts (default \(defaultAttemptLimit)).",
                range: quizLimitRange),
            "offset": offset,
            "character_offset": characterOffset("quizid"),
            "max_characters": maxCharacters("quizid"),
        ]),
        annotations: readOnly, effect: .read, on: "quiz"
    )

    static let events = Tool(
        name: eventsName,
        title: "Upcoming action events",
        description: """
            Lists the calendar action events (deadlines, things to do) of the allowed courses, from now on with no end unless 'from_date' and 'to_date' bound them, both included. One date alone runs to the end, so 'to_date' alone starts at the earliest event; with neither, each call starts at its own now.

            Returns \(defaultEventLimit) events to a page, by date and then id, under from_date and to_date, each with id, name, courseid, course (its full name), module (the activity type), instance, event_type, date, start, overdue, url, action (name and actionable) and description, cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(properties: [
            "from_date": string("Earliest date, inclusive. \(DateArgument.help) Omit for now, or with to_date for no start."),
            "to_date": string("Latest date, inclusive: a bare date includes that whole day. \(DateArgument.help) Omit for no end."),
            "eventid": identifier("Return this one event, with its description whole, searched within the dates. The id of an event from moodle_list_events."),
            "limit": limit("events", range: eventLimitRange, default: defaultEventLimit),
            "offset": offset,
            "character_offset": characterOffset("eventid"),
            "max_characters": maxCharacters("eventid"),
        ]),
        annotations: readOnly, effect: .read, on: "calendar event"
    )

    static let notifications = Tool(
        name: notificationsName,
        title: "Notifications",
        description: """
            Lists your notifications that can be attributed to an allowed course. Reading does not mark them read.

            Returns \(defaultNotificationLimit) notifications to a page, newest first, under unread_count, each with id, courseid, course (its full name), subject, date, read, read_at, context_url, context_name, component, event_type and text, cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(properties: [
            "notificationid": identifier(
                "Return this one notification, with its text whole, searched from offset on: pass the offset of the page that listed it. The id of a notification from moodle_list_notifications."),
            "limit": limit("notifications", range: notificationLimitRange, default: defaultNotificationLimit),
            "offset": offsetCountingEvery("notifications"),
            "character_offset": characterOffset("notificationid"),
            "max_characters": maxCharacters("notificationid"),
        ]),
        annotations: readOnly, effect: .read, on: "notification"
    )

    static let forums = Tool(
        name: forumsName,
        title: "Forums",
        description: """
            Lists the forums of one or every allowed course.

            Returns \(defaultForumLimit) forums to a page, by course and then id, each with its id, cmid, courseid, course (its full name), name, type, number of discussions, unread posts and dates. Introductions are cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "forumid": identifier("Return this one forum, with its introduction whole. The id of a forum from moodle_list_forums."),
            "limit": limit("forums", range: forumLimitRange, default: defaultForumLimit),
            "offset": offset,
            "character_offset": characterOffset("forumid"),
            "max_characters": maxCharacters("forumid"),
        ]),
        annotations: readOnly, effect: .read, on: "forum"
    )

    static let forumDiscussions = Tool(
        name: forumDiscussionsName,
        title: "Forum discussions",
        description: """
            Lists the discussions of one forum. It cannot post.

            Returns \(defaultDiscussionLimit) discussions to a page, pinned first and then by latest activity, under forumid, forum (its name), courseid and course (its full name), each with discussionid, first_postid, subject, author, created, last_post, last_author, replies, unread, pinned and message, cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(
            properties: [
                "forumid": identifier("A forum id from moodle_list_forums."),
                "limit": limit("discussions", range: discussionLimitRange, default: defaultDiscussionLimit),
                "offset": offset,
            ], required: ["forumid"]),
        annotations: readOnly, effect: .read, on: "forum discussion"
    )

    static let discussionPosts = Tool(
        name: discussionPostsName,
        title: "Discussion posts",
        description: """
            Lists the posts of one discussion. It does not mark posts read and cannot reply.

            Returns \(defaultPostLimit) posts to a page, oldest first (then by id), under discussionid, discussion (its subject), forumid, forum (its name), courseid and course (its full name), each with id, parentid, subject, author, created, unread, private_reply, deleted, attachments (filename, size_bytes, modified, url) and message, cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(
            properties: [
                "discussionid": identifier("A discussionid from moodle_list_forum_discussions."),
                "postid": identifier("Return this one post of the discussion, with its message whole. The id of a post from moodle_list_discussion_posts."),
                "limit": limit("posts", range: postLimitRange, default: defaultPostLimit),
                "offset": offset,
                "character_offset": characterOffset("postid"),
                "max_characters": maxCharacters("postid"),
            ],
            required: ["discussionid"]),
        annotations: readOnly, effect: .read, on: "forum post"
    )

    static let conversations = Tool(
        name: conversationsName,
        title: "Message conversations",
        description: """
            Lists your message conversations: every private conversation (one to one, and with yourself), which belongs to no course and so is not limited by the allowed courses, and the group conversations of the allowed courses only. It cannot send.

            Returns \(defaultConversationLimit) conversations to a page, most recent first, each with id, type (individual, group or self), name, course (for a group conversation), members (their names), member_count, unread, read and last_message (from, date, text cut to \(clipWidth) characters, as plain text and as HTML). \(dateMeaning)
            """,
        inputSchema: object(properties: [
            "limit": limit("conversations", range: conversationLimitRange, default: defaultConversationLimit),
            "offset": offsetCountingEvery("conversations"),
        ]),
        annotations: readOnly, effect: .read, on: "conversation"
    )

    static let conversationGet = Tool(
        name: conversationGetName,
        title: "Conversation messages",
        description: """
            Reads the messages of one conversation, which is searched for among the most recent conversations, as many as \(workBudget.components.seconds) seconds allow. It does not mark messages read and cannot send.

            Returns \(defaultMessageLimit) messages to a page, newest first, under conversationid, conversation (its name, or its members when it has none), type and newest_first, each with id, from (the sender), from_you, date and text, cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)

            Refuses a conversation that moodle_list_conversations does not show, and a group conversation of a course that is not allowed. \(dateMeaning)
            """,
        inputSchema: object(
            properties: [
                "conversationid": identifier("An id from moodle_list_conversations."),
                "messageid": identifier(
                    "Return this one message, with its text whole, searched from offset on: pass the offset of the page that listed it. The id of a message from moodle_get_conversation."),
                "limit": limit("messages", range: messageLimitRange, default: defaultMessageLimit),
                "offset": offset,
                "character_offset": characterOffset("messageid"),
                "max_characters": maxCharacters("messageid"),
            ], required: ["conversationid"]),
        annotations: readOnly, effect: .read, on: "conversation"
    )

    static let grades = Tool(
        name: gradesName,
        title: "Grades",
        description: """
            Reads your grade items in one allowed course.

            Returns \(defaultGradeLimit) grade items to a page, in grade book order, under courseid and course (its full name), each with id, name, type, module, cmid, grade (as the site formats it), grade_raw, range, min, max, percentage, weight, submitted, graded and feedback, cut to \(clipWidth) characters, as plain text and as HTML. \(dateMeaning)
            """,
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "itemid": identifier("Return this one grade item, with its feedback whole. The id of an item from moodle_get_grades."),
                "limit": limit("grade items", range: gradeLimitRange, default: defaultGradeLimit),
                "offset": offset,
                "character_offset": characterOffset("itemid"),
                "max_characters": maxCharacters("itemid"),
            ], required: ["courseid"]),
        annotations: readOnly, effect: .read, on: "grade item"
    )

    static let profile = Tool(
        name: profileName,
        title: "Profile fields",
        description: """
            Reads your city and your custom profile fields, or one field with 'shortname'. Nothing else of the profile is read.

            Returns \(defaultProfileFieldLimit) fields to a page, in Moodle's order, under city, each with shortname, name and value (cut to \(clipWidth) characters); with 'shortname', that field alone as custom_field, its value in a window of \(defaultMaxCharacters) characters.
            """,
        inputSchema: object(properties: [
            "shortname": string("Return this one custom field, by its shortname, with its value whole."),
            "limit": limit("custom fields", range: profileFieldLimitRange, default: defaultProfileFieldLimit),
            "offset": offset,
            "character_offset": characterOffset("shortname"),
            "max_characters": maxCharacters("shortname"),
        ]),
        annotations: readOnly, effect: .read, on: "profile field"
    )
}
