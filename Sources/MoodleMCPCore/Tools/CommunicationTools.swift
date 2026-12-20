import Foundation

extension MoodleTools {

    func forums(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let courseID = try arguments.optionalIdentifier("courseid")
        let forumID = try arguments.optionalIdentifier("forumid")
        let page = try arguments.page(defaultLimit: ToolCatalog.defaultForumLimit, limits: ToolCatalog.forumLimitRange)
        let window = try arguments.window()
        let courseIDs = try session.scope.resolve(courseID)
        if let courseID { concerning(try await courseObject(courseID)) }
        let names = try await courseNames()
        let forums = try await allowedForums(courseIDs).sorted {
            ($0["course"].int ?? 0, $0["id"].int ?? 0) < ($1["course"].int ?? 0, $1["id"].int ?? 0)
        }
        if let forumID {
            guard let forum = forums.first(where: { $0["id"].int == forumID }) else {
                throw .badArgument(name: "forumid", reason: "forum \(forumID) is not in an allowed course. Call moodle_list_forums.")
            }
            let text = Rows.one(
                Self.forum(forum, courseNames: names), characterOffset: window.characterOffset,
                maxCharacters: window.maxCharacters, notices: arguments.notices)
            return Answer(text, objects: [Self.forumObject(forum)])
        }
        let rows: [Out?] = forums.map { Self.forum($0, courseNames: names) }
        let readOne = "moodle_list_forums, passing its forumid"
        let text = Rows.page(
            Array(rows.dropFirst(page.offset)), offset: page.offset, limit: page.limit, extent: .total(rows.count),
            things: "forums", notices: arguments.notices, readOne: ["intro": readOne, "intro_html": readOne],
            render: Out.array)
        return Answer(text, objects: forums.dropFirst(page.offset).prefix(page.limit).map(Self.forumObject))
    }

    static func forumObject(_ forum: JSON) -> TouchedObject {
        TouchedObject(name: forum["name"].string ?? "Forum \(forum["id"].int ?? 0)", identifier: forum["id"].int.map(String.init))
    }

    private static func forum(_ forum: JSON, courseNames: [Int: String]) -> Out {
        var row: [String: Out] = [
            "id": .int(forum["id"]), "cmid": .int(forum["cmid"]), "courseid": .int(forum["course"]),
            "course": forum["course"].int.flatMap { courseNames[$0] }.map(Out.string) ?? .null,
            "name": .str(forum["name"]), "type": .str(forum["type"]),
            "discussions": .int(forum["numdiscussions"]), "unread_posts": .int(forum["unreadpostscount"]),
            "due": .date(forum["duedate"]), "cutoff": .date(forum["cutoffdate"]),
        ]
        Out.html(forum["intro"], into: &row, key: "intro")
        return .object(row)
    }

    private func allowedForums(_ courseIDs: [Int]) async throws(MoodleError) -> [JSON] {
        let answer = try await session.client.callJSON(.forums, [.ints("courseids", courseIDs)])
        return answer.array.filter { $0["course"].int.map(session.scope.contains) ?? false }
    }

    func forumDiscussions(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let forumID = try arguments.requiredIdentifier("forumid")
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultDiscussionLimit, limits: ToolCatalog.discussionLimitRange)
        guard !session.scope.allowed.isEmpty else { throw .noAllowedCourses }
        let forums = try await allowedForums(session.scope.allowed.sorted())
        guard let forum = forums.first(where: { $0["id"].int == forumID }) else {
            throw .badArgument(name: "forumid", reason: "forum \(forumID) is not in an allowed course. Call moodle_list_forums.")
        }
        let forumObject = Self.forumObject(forum)
        concerning(forumObject)
        let courseID = forum["course"].int
        let courseName = try await courseNames()[courseID ?? 0]
        let size = page.limit + 1
        let first = page.offset / size
        let skip = page.offset - first * size
        var discussions = try await discussionPage(forumID, page: first, size: size)
        if skip > 0, discussions.count == size {
            discussions += try await discussionPage(forumID, page: first + 1, size: size)
        }
        let rest = Array(discussions.dropFirst(skip).prefix(size))
        let rows: [Out?] = rest.prefix(page.limit).map(Self.discussion)
        let readOne = "moodle_list_discussion_posts, passing its discussionid and its first_postid as postid"
        let text = Rows.page(
            rows, offset: page.offset, limit: page.limit, extent: rest.count > page.limit ? .moreAfter : .endsHere,
            things: "discussions", notices: arguments.notices,
            readOne: ["message": readOne, "message_html": readOne]
        ) {
            .object([
                "forumid": .int(forumID), "forum": .string(forumObject.name), "courseid": .int(courseID ?? 0),
                "course": courseName.map(Out.string) ?? .null, "discussions": .array($0),
            ])
        }
        let shown = rest.prefix(page.limit).map { discussion in
            TouchedObject(
                name: (discussion["subject"].string ?? discussion["name"].string) ?? "Discussion",
                identifier: discussion["discussion"].int.map(String.init))
        }
        return Answer(text, objects: [forumObject] + shown)
    }

    private func discussionPage(_ forumID: Int, page: Int, size: Int) async throws(MoodleError) -> [JSON] {
        try await session.client.callJSON(
            .forumDiscussions,
            [.int("forumid", forumID), .value("sortorder", "-1"), .int("page", page), .int("perpage", size)]
        )["discussions"].array
    }

    private static func discussion(_ discussion: JSON) -> Out {
        var row: [String: Out] = [
            "discussionid": .int(discussion["discussion"]), "first_postid": .int(discussion["id"]),
            "subject": .str(discussion["subject"].isNull ? discussion["name"] : discussion["subject"]),
            "author": .str(discussion["userfullname"]), "created": .date(discussion["created"]),
            "last_post": .date(discussion["timemodified"]), "last_author": .str(discussion["usermodifiedfullname"]),
            "replies": .int(discussion["numreplies"]), "unread": .int(discussion["numunread"]),
            "pinned": .bool(discussion["pinned"]),
        ]
        Out.html(discussion["message"], into: &row, key: "message")
        return .object(row)
    }

    func discussionPosts(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let discussionID = try arguments.requiredIdentifier("discussionid")
        let postID = try arguments.optionalIdentifier("postid")
        let page = try arguments.page(defaultLimit: ToolCatalog.defaultPostLimit, limits: ToolCatalog.postLimitRange)
        let window = try arguments.window()
        guard !session.scope.allowed.isEmpty else { throw .noAllowedCourses }
        let answer = try await session.client.callJSON(
            .discussionPosts,
            [.int("discussionid", discussionID), .value("sortby", "created"), .value("sortdirection", "ASC")])
        guard let courseID = answer["courseid"].int, session.scope.contains(courseID) else {
            throw .badArgument(name: "discussionid", reason: "discussion \(discussionID) is not in an allowed course. Call moodle_list_forum_discussions.")
        }
        let posts = answer["posts"].array.sorted {
            ($0["timecreated"].int ?? 0, $0["id"].int ?? 0) < ($1["timecreated"].int ?? 0, $1["id"].int ?? 0)
        }
        let courseObject = try await courseObject(courseID)
        let forum = try await allowedForums([courseID]).first { $0["id"].int == answer["forumid"].int }
        let subject = posts.first { ($0["parentid"].int ?? 0) == 0 }?["subject"].string ?? posts.first?["subject"].string
        let discussionObject = TouchedObject(name: subject ?? "Discussion \(discussionID)", identifier: String(discussionID))
        concerning(discussionObject)
        var heading: [String: Out] = [
            "discussionid": .int(discussionID), "discussion": .string(discussionObject.name),
            "forumid": .int(answer["forumid"]), "courseid": .int(courseID), "course": .string(courseObject.name),
        ]
        heading["forum"] = forum.flatMap { $0["name"].string }.map(Out.string) ?? .null
        if let postID {
            guard let post = posts.first(where: { $0["id"].int == postID }) else {
                throw .badArgument(name: "postid", reason: "discussion \(discussionID) has no post \(postID). Call moodle_list_discussion_posts.")
            }
            let text = Rows.one(
                Self.post(post), characterOffset: window.characterOffset, maxCharacters: window.maxCharacters,
                notices: arguments.notices
            ) { .object(heading.merging(["post": $0]) { _, new in new }) }
            return Answer(
                text,
                objects: [discussionObject, TouchedObject(name: post["subject"].string ?? "Post \(postID)", identifier: String(postID))])
        }
        let rows: [Out?] = posts.map(Self.post)
        let readOne = "moodle_list_discussion_posts, passing its id as postid"
        let text = Rows.page(
            Array(rows.dropFirst(page.offset)), offset: page.offset, limit: page.limit, extent: .total(rows.count),
            things: "posts", notices: arguments.notices, readOne: ["message": readOne, "message_html": readOne]
        ) { .object(heading.merging(["posts": .array($0)]) { _, new in new }) }
        return Answer(text, objects: [discussionObject])
    }

    private static func post(_ post: JSON) -> Out {
        var row: [String: Out] = [
            "id": .int(post["id"]), "parentid": .int(post["parentid"]), "subject": .str(post["subject"]),
            "author": .str(post["author"]["fullname"]), "created": .date(post["timecreated"]),
            "unread": .bool(post["unread"]), "private_reply": .bool(post["isprivatereply"]),
            "deleted": .bool(post["isdeleted"]),
            "attachments": .array(post["attachments"].array.map(attachment)),
        ]
        Out.html(post["message"], into: &row, key: "message")
        return .object(row)
    }

    static let conversationTypes = [1: "individual", 2: "group", 3: "self"]

    private func conversationPage(limit: Int, offset: Int) async throws(MoodleError) -> [JSON] {
        let userID = try await session.userID()
        do {
            return try await session.client.callJSON(
                .conversations, [.int("userid", userID), .int("limitfrom", offset), .int("limitnum", limit)]
            )["conversations"].array
        } catch .moodleException(errorCode: "disabled", message: _) {
            throw .messagingDisabled
        }
    }

    private static func isShown(_ conversation: JSON, allowedNames: Set<String>) -> Bool {
        guard conversation["type"].int == 2 else { return true }
        return conversation["subname"].string.map(allowedNames.contains) ?? false
    }

    func conversations(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultConversationLimit, limits: ToolCatalog.conversationLimitRange)
        let allowedNames = try await session.uniqueAllowedCourseNames()
        let fetched = try await conversationPage(limit: page.limit + 1, offset: page.offset)
        let rows: [Out?] = fetched.prefix(page.limit).map { conversation in
            Self.isShown(conversation, allowedNames: allowedNames) ? Self.conversation(conversation) : nil
        }
        let text = Rows.page(
            rows, offset: page.offset, limit: page.limit, extent: fetched.count > page.limit ? .moreAfter : .endsHere,
            things: "conversations", notices: arguments.notices,
            readOne: ["text": "moodle_get_conversation, passing its id as conversationid", "text_html": "moodle_get_conversation, passing its id as conversationid"],
            hidden: { "\($0) of these conversations are group conversations of other courses and are never shown." }
        ) { .object(["conversations": .array($0)]) }
        let shown = fetched.prefix(page.limit).filter { Self.isShown($0, allowedNames: allowedNames) }.map(Self.conversationObject)
        return Answer(text, objects: shown)
    }

    static func conversationName(_ conversation: JSON) -> String {
        if let name = conversation["name"].string, !name.isEmpty { return name }
        let members = conversation["members"].array.compactMap { $0["fullname"].string }
        return members.isEmpty ? "Conversation \(conversation["id"].int ?? 0)" : members.joined(separator: ", ")
    }

    static func conversationObject(_ conversation: JSON) -> TouchedObject {
        TouchedObject(name: conversationName(conversation), identifier: conversation["id"].int.map(String.init))
    }

    private static func conversation(_ conversation: JSON) -> Out {
        let members = Dictionary(
            conversation["members"].array.compactMap { member in member["id"].int.map { ($0, member["fullname"].string) } },
            uniquingKeysWith: { first, _ in first })
        var lastRow: Out = .null
        if let last = conversation["messages"].array.first {
            var row: [String: Out] = [
                "from": last["useridfrom"].int.flatMap { members[$0] ?? nil }.map(Out.string) ?? .null,
                "date": .date(last["timecreated"]),
            ]
            Out.html(last["text"], into: &row, key: "text")
            lastRow = .object(row)
        }
        return .object([
            "id": .int(conversation["id"]),
            "type": conversation["type"].int.flatMap { conversationTypes[$0] }.map(Out.string) ?? .null,
            "name": .str(conversation["name"]), "course": .str(conversation["subname"]),
            "members": .array(conversation["members"].array.map { .str($0["fullname"]) }),
            "member_count": .int(conversation["membercount"]),
            "unread": .int(conversation["unreadcount"]), "read": .bool(conversation["isread"]),
            "last_message": lastRow,
        ])
    }

    func conversation(_ arguments: Arguments, budget: Budget) async throws(MoodleError) -> Answer {
        let conversationID = try arguments.requiredIdentifier("conversationid")
        let messageID = try arguments.optionalIdentifier("messageid")
        let page = try arguments.page(defaultLimit: ToolCatalog.defaultMessageLimit, limits: ToolCatalog.messageLimitRange)
        let window = try arguments.window()
        let allowedNames = try await session.uniqueAllowedCourseNames()
        let batch = ToolCatalog.conversationsPerRequest
        var searched = 0
        var found: JSON?
        search: while true {
            if searched > 0, budget.isSpent {
                throw .badArgument(
                    name: "conversationid",
                    reason: """
                        conversation \(conversationID) was not among the \(searched) most recent conversations, \
                        which are as many as one call can search.
                        """)
            }
            let conversations = try await conversationPage(limit: batch, offset: searched)
            searched += conversations.count
            if let match = conversations.first(where: { $0["id"].int == conversationID }),
                Self.isShown(match, allowedNames: allowedNames)
            {
                found = match
                break search
            }
            if conversations.count < batch || conversations.contains(where: { $0["id"].int == conversationID }) {
                throw .badArgument(
                    name: "conversationid", reason: "conversation \(conversationID) is not one this server shows. Call moodle_list_conversations.")
            }
        }
        let userID = try await session.userID()
        guard let found else { throw .unexpectedResponse("the conversation was not kept after the search.") }
        let conversationObject = Self.conversationObject(found)
        concerning(conversationObject)
        let named: [String: Out] = [
            "conversationid": .int(conversationID), "conversation": .string(conversationObject.name),
            "type": found["type"].int.flatMap { Self.conversationTypes[$0] }.map(Out.string) ?? .null,
        ]

        if let messageID {
            let size = ToolCatalog.messagesPerRequest
            var scanned = 0
            for request in 0..<ToolCatalog.scanRequests {
                if request > 0, budget.isSpent { break }
                let answer = try await messagePage(
                    conversationID, userID: userID, limit: size, offset: page.offset + request * size)
                let members = Self.members(answer)
                let messages = answer["messages"].array
                scanned += messages.count
                if let message = messages.first(where: { $0["id"].int == messageID }) {
                    let text = Rows.one(
                        Self.message(message, members: members, userID: userID),
                        characterOffset: window.characterOffset, maxCharacters: window.maxCharacters,
                        notices: arguments.notices
                    ) { .object(named.merging(["message": $0]) { _, new in new }) }
                    return Answer(text, objects: [conversationObject])
                }
                if messages.count < size {
                    throw .badArgument(
                        name: "messageid",
                        reason: "conversation \(conversationID) has no message \(messageID) at or after offset=\(page.offset).")
                }
            }
            throw .badArgument(
                name: "messageid",
                reason: "message \(messageID) was not found. " + Notice.scanStopped(after: scanned, things: "messages", narrowBy: "offset"))
        }

        let answer = try await messagePage(conversationID, userID: userID, limit: page.limit + 1, offset: page.offset)
        let members = Self.members(answer)
        let messages = answer["messages"].array
        let rows: [Out?] = messages.prefix(page.limit).map { Self.message($0, members: members, userID: userID) }
        let readOne = "moodle_get_conversation, passing its id as messageid and this page's offset"
        let text = Rows.page(
            rows, offset: page.offset, limit: page.limit, extent: messages.count > page.limit ? .moreAfter : .endsHere,
            things: "messages", notices: arguments.notices, readOne: ["text": readOne, "text_html": readOne]
        ) { .object(named.merging(["newest_first": .bool(true), "messages": .array($0)]) { _, new in new }) }
        return Answer(text, objects: [conversationObject])
    }

    private func messagePage(_ conversationID: Int, userID: Int, limit: Int, offset: Int) async throws(MoodleError) -> JSON {
        try await session.client.callJSON(
            .conversationMessages,
            [.int("currentuserid", userID), .int("convid", conversationID), .int("limitfrom", offset),
             .int("limitnum", limit), .value("newest", "1")])
    }

    private static func members(_ answer: JSON) -> [Int: String?] {
        Dictionary(
            answer["members"].array.compactMap { member in member["id"].int.map { ($0, member["fullname"].string) } },
            uniquingKeysWith: { first, _ in first })
    }

    private static func message(_ message: JSON, members: [Int: String?], userID: Int) -> Out {
        var row: [String: Out] = [
            "id": .int(message["id"]),
            "from": message["useridfrom"].int.flatMap { members[$0] ?? nil }.map(Out.string) ?? .null,
            "from_you": .bool(message["useridfrom"].int.map { JSON.bool($0 == userID) } ?? .null),
            "date": .date(message["timecreated"]),
        ]
        Out.html(message["text"], into: &row, key: "text")
        return .object(row)
    }

    func notifications(_ arguments: Arguments, budget: Budget) async throws(MoodleError) -> Answer {
        let notificationID = try arguments.optionalIdentifier("notificationid")
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultNotificationLimit, limits: ToolCatalog.notificationLimitRange)
        let window = try arguments.window()
        guard !session.scope.allowed.isEmpty else { throw .noAllowedCourses }
        let userID = try await session.userID()
        let modules = try await session.moduleIndex()
        let names = try await courseNames()
        func shown(_ notification: JSON) -> Out? {
            guard let courseID = Self.attribute(notification, modules: modules), session.scope.contains(courseID)
            else { return nil }
            return Self.notification(notification, courseID: courseID, courseName: names[courseID])
        }
        func object(_ notification: JSON) -> TouchedObject {
            TouchedObject(
                name: notification["subject"].string ?? "Notification \(notification["id"].int ?? 0)",
                identifier: notification["id"].int.map(String.init))
        }

        if let notificationID {
            let size = ToolCatalog.notificationsPerRequest
            var scanned = 0
            for request in 0..<ToolCatalog.scanRequests {
                if request > 0, budget.isSpent { break }
                let answer = try await notificationPage(userID: userID, limit: size, offset: page.offset + request * size)
                let notifications = answer["notifications"].array
                scanned += notifications.count
                if let match = notifications.first(where: { $0["id"].int == notificationID }) {
                    guard let row = shown(match) else {
                        throw .badArgument(name: "notificationid", reason: "notification \(notificationID) is not one this server shows.")
                    }
                    let text = Rows.one(
                        row, characterOffset: window.characterOffset, maxCharacters: window.maxCharacters,
                        notices: arguments.notices)
                    return Answer(text, objects: [object(match)])
                }
                if notifications.count < size {
                    throw .badArgument(
                        name: "notificationid",
                        reason: "no notification \(notificationID) at or after offset=\(page.offset). Call moodle_list_notifications.")
                }
            }
            throw .badArgument(
                name: "notificationid",
                reason: "notification \(notificationID) was not found. "
                    + Notice.scanStopped(after: scanned, things: "notifications", narrowBy: "offset"))
        }

        let answer = try await notificationPage(userID: userID, limit: page.limit + 1, offset: page.offset)
        let notifications = answer["notifications"].array
        let rows = notifications.prefix(page.limit).map(shown)
        let readOne = "moodle_list_notifications, passing its notificationid and this page's offset"
        let text = Rows.page(
            Array(rows), offset: page.offset, limit: page.limit,
            extent: notifications.count > page.limit ? .moreAfter : .endsHere, things: "notifications",
            notices: arguments.notices, readOne: ["text": readOne, "text_html": readOne],
            hidden: { "\($0) of these notifications belong to no allowed course, or to none that can be told, and are never shown." }
        ) { .object(["unread_count": .int(answer["unreadcount"]), "notifications": .array($0)]) }
        let kept = notifications.prefix(page.limit).filter { shown($0) != nil }.map(object)
        return Answer(text, objects: kept)
    }

    private func notificationPage(userID: Int, limit: Int, offset: Int) async throws(MoodleError) -> JSON {
        try await session.client.callJSON(
            .popupNotifications,
            [.int("useridto", userID), .value("newestfirst", "1"), .int("limit", limit), .int("offset", offset)])
    }

    private static func notification(_ notification: JSON, courseID: Int, courseName: String?) -> Out {
        var row: [String: Out] = [
            "id": .int(notification["id"]), "courseid": .int(courseID),
            "course": courseName.map(Out.string) ?? .null, "subject": .str(notification["subject"]),
            "date": .date(notification["timecreated"]), "read": .bool(notification["read"]),
            "read_at": .date(notification["timeread"]), "context_url": .url(notification["contexturl"]),
            "context_name": .str(notification["contexturlname"]), "component": .str(notification["component"]),
            "event_type": .str(notification["eventtype"]),
        ]
        let html = notification["fullmessagehtml"].string.flatMap { $0.isEmpty ? nil : $0 }
        if let html {
            Out.html(.string(html), into: &row, key: "text")
        } else {
            row["text"] = .str(notification["fullmessage"].isNull ? notification["smallmessage"] : notification["fullmessage"])
            row["text_html"] = .null
        }
        return .object(row)
    }

    static func attribute(_ notification: JSON, modules: [Int: Int]) -> Int? {
        if let custom = notification["customdata"].string, let data = custom.data(using: .utf8),
            let json = try? JSON.parse(data)
        {
            if let course = json["courseid"].int { return course }
            if let cmid = json["cmid"].int, let course = modules[cmid] { return course }
        }
        guard let raw = notification["contexturl"].string, let url = URLComponents(string: raw) else { return nil }
        let query = Dictionary((url.queryItems ?? []).compactMap { item in item.value.map { (item.name, $0) } }, uniquingKeysWith: { a, _ in a })
        if url.path.hasSuffix("/course/view.php"), let id = query["id"].flatMap(Int.init) { return id }
        if let course = query["course"].flatMap(Int.init) ?? query["courseid"].flatMap(Int.init) { return course }
        if url.path.contains("/mod/"), let id = query["id"].flatMap(Int.init) { return modules[id] }
        return nil
    }
}
