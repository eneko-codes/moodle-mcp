import Foundation

public enum ToolCatalog {

    static let prefix = "moodle"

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

    public static func all() -> [Tool] {
        [
            ChosenFolders.tool(prefix: prefix),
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

    static let courseID = identifier("ID of an allowed course.")
    static let optionalCourseID = identifier("ID of an allowed course; omitted, every allowed course.")

    static func limit(_ things: String, range: ClosedRange<Int>, default value: Int) -> Value {
        integer("Most \(things) to return.", range: range, default: value)
    }

    static func offsetCountingEvery(_ things: String) -> Value {
        integer(
            "Number of \(things) to skip, counting every one, shown or not.",
            range: offsetRange, default: 0)
    }

    static let offset = integer("Number of rows to skip.", range: offsetRange, default: 0)

    static func characterOffset(_ selector: String) -> Value {
        integer("With \(selector): characters of each long text to skip.", range: offsetRange, default: 0)
    }

    static func maxCharacters(_ selector: String) -> Value {
        integer(
            "With \(selector): most characters of each long text to return.",
            range: maxCharactersRange, default: defaultMaxCharacters)
    }

    static let readOnly = Tool.Annotations(
        readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: true)

    static let status = Tool(
        name: statusName,
        title: "Moodle reachability",
        description: "Checks that the stored token still works with the Moodle site and reports the site, its release and the person it belongs to.",
        inputSchema: object(properties: [:]),
        annotations: readOnly, effect: .read, on: "site"
    )

    static let courses = Tool(
        name: coursesName,
        title: "Allowed courses",
        description: "Lists the allowed courses, from the person's enrolments on the site.",
        inputSchema: object(properties: [
            "limit": limit("courses", range: courseLimitRange, default: defaultCourseLimit),
            "offset": offset,
        ]),
        annotations: readOnly, effect: .read, on: "course"
    )

    static let courseContents = Tool(
        name: courseContentsName,
        title: "Course contents",
        description: "Reads the sections and modules of one allowed course, or one section or one module of it.",
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "cmid": identifier("ID of one module, read whole with its files."),
                "sectionid": identifier("ID of one section, read whole; not its number."),
                "limit": integer("Most entries to return, or with cmid most files.", range: entryLimitRange),
                "offset": offset,
                "character_offset": characterOffset("cmid or sectionid"),
                "max_characters": maxCharacters("cmid or sectionid"),
            ], required: ["courseid"]),
        annotations: readOnly, effect: .read, on: "course module"
    )

    static let fileDownload = Tool(
        name: fileDownloadName,
        title: "Download a course file",
        description: "Saves one file of an allowed course into the chosen folder under its own name.",
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "url": string("URL of the file, as listed for its module."),
            ], required: ["courseid", "url"]),
        annotations: .init(readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true),
        effect: .create, on: "file",
        unconfirmedBecause:
            "Creates one new file in the chosen folder under its own name, numbered when that name is taken: nothing is overwritten and nothing on the site changes."
    )

    static let assignments = Tool(
        name: assignmentsName,
        title: "Assignments",
        description: "Lists the assignments of one or every allowed course, or one assignment, with the person's submission and grade.",
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "assignmentid": identifier("ID of one assignment, read whole."),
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
        description: "Lists the quizzes of one or every allowed course, or one quiz, with the person's attempts.",
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "quizid": identifier("ID of one quiz, read whole with every attempt."),
            "limit": integer("Most quizzes to return, or with quizid most attempts.", range: quizLimitRange),
            "offset": offset,
            "character_offset": characterOffset("quizid"),
            "max_characters": maxCharacters("quizid"),
        ]),
        annotations: readOnly, effect: .read, on: "quiz"
    )

    static let events = Tool(
        name: eventsName,
        title: "Upcoming action events",
        description: "Lists the calendar action events of the allowed courses, such as deadlines, optionally between two dates.",
        inputSchema: object(properties: [
            "from_date": string("Earliest date, inclusive; omitted, now."),
            "to_date": string("Latest date, inclusive; omitted, no end."),
            "eventid": identifier("ID of one event, read whole."),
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
        description: "Lists the person's notifications that belong to an allowed course.",
        inputSchema: object(properties: [
            "notificationid": identifier("ID of one notification, read whole."),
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
        description: "Lists the forums of one or every allowed course.",
        inputSchema: object(properties: [
            "courseid": optionalCourseID,
            "forumid": identifier("ID of one forum, read whole."),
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
        description: "Lists the discussions of one forum.",
        inputSchema: object(
            properties: [
                "forumid": identifier("ID of a forum."),
                "limit": limit("discussions", range: discussionLimitRange, default: defaultDiscussionLimit),
                "offset": offset,
            ], required: ["forumid"]),
        annotations: readOnly, effect: .read, on: "forum discussion"
    )

    static let discussionPosts = Tool(
        name: discussionPostsName,
        title: "Discussion posts",
        description: "Lists the posts of one discussion.",
        inputSchema: object(
            properties: [
                "discussionid": identifier("ID of a discussion."),
                "postid": identifier("ID of one post, read whole."),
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
        description: "Lists the person's message conversations.",
        inputSchema: object(properties: [
            "limit": limit("conversations", range: conversationLimitRange, default: defaultConversationLimit),
            "offset": offsetCountingEvery("conversations"),
        ]),
        annotations: readOnly, effect: .read, on: "conversation"
    )

    static let conversationGet = Tool(
        name: conversationGetName,
        title: "Conversation messages",
        description: "Reads the messages of one conversation.",
        inputSchema: object(
            properties: [
                "conversationid": identifier("ID of a conversation."),
                "messageid": identifier("ID of one message, read whole."),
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
        description: "Reads the person's grade items in one allowed course.",
        inputSchema: object(
            properties: [
                "courseid": courseID,
                "itemid": identifier("ID of one grade item, read whole."),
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
        description: "Reads the person's city and custom profile fields, or one field.",
        inputSchema: object(properties: [
            "shortname": string("Shortname of one custom field, read whole."),
            "limit": limit("custom fields", range: profileFieldLimitRange, default: defaultProfileFieldLimit),
            "offset": offset,
            "character_offset": characterOffset("shortname"),
            "max_characters": maxCharacters("shortname"),
        ]),
        annotations: readOnly, effect: .read, on: "profile field"
    )
}
