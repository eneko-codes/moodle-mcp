import Foundation
import Testing

@testable import MoodleMCPCore

enum Answers {
    static let site = "https://moodle.example.test"
    static let tokenURL = "\(site)/webservice/pluginfile.php/501/mod_resource/content/1/Unit%201.pdf?forcedownload=1&token=\(fakeToken)"

    static let contents = """
        [{"id":11,"section":0,"name":"General","visible":1,"summary":"<p>Welcome &amp; <a href=\\"https://x.test/guide?token=\(fakeToken)\\">guide</a></p>",
          "modules":[
            {"id":301,"instance":1,"modname":"resource","name":"Unit 1","visible":1,"uservisible":true,"contextid":501,
             "url":"\(site)/mod/resource/view.php?id=301",
             "dates":[{"label":"Abierto:","timestamp":1795215540}],
             "completiondata":{"state":1,"timecompleted":1795215540,"isautomatic":false},
             "contents":[{"type":"file","filename":"Unit 1.pdf","filesize":1234,"timemodified":1795215540,"mimetype":"application/pdf",
               "fileurl":"\(tokenURL)"}]},
            {"id":302,"instance":7,"modname":"assign","name":"Assignment 1","visible":1,"uservisible":true,"contextid":502,
             "url":"\(site)/mod/assign/view.php?id=302","dates":[],"contents":[]}
          ]}]
        """

    static let tutorialContents = """
        [{"id":21,"section":0,"name":"General","visible":1,"summary":"",
          "modules":[{"id":601,"instance":3,"modname":"resource","name":"Seminar guide","visible":1,"uservisible":true,
            "contextid":601,"url":"\(site)/mod/resource/view.php?id=601","dates":[],"contents":[]}]}]
        """

    static let assignments = """
        {"courses":[
          {"id":9001,"assignments":[{"id":7,"cmid":302,"name":"Assignment 1","allowsubmissionsfromdate":1795215540,"duedate":1795215540,
            "cutoffdate":0,"gradingduedate":0,"grade":10,"intro":"<p>Entrega el <b>informe</b></p>",
            "introattachments":[{"filename":"enunciado.pdf","filesize":10,"timemodified":0,"fileurl":"\(site)/webservice/pluginfile.php/502/mod_assign/intro/enunciado.pdf?token=\(fakeToken)"}]},
            {"id":8,"cmid":303,"name":"Con escala","duedate":0,"grade":-3,"intro":""}]},
          {"id":9100,"assignments":[{"id":99,"cmid":999,"name":"Assignment Ajena","duedate":0,"grade":10,"intro":""}]}]}
        """

    static let submissionStatus = """
        {"lastattempt":{"submission":{"status":"submitted","timemodified":1795215540},"gradingstatus":"graded"},
         "feedback":{"grade":{"grade":"8.50000","timemodified":1795215540},"gradefordisplay":"8,50&nbsp;/&nbsp;10,00"}}
        """

    static let quizzes = """
        {"quizzes":[{"id":40,"course":9001,"coursemodule":304,"name":"Test 1","intro":"<p>Quiz</p>","timeopen":1795215540,
           "timeclose":0,"timelimit":1800,"attempts":2,"grade":10,"sumgrades":20},
          {"id":41,"course":9100,"coursemodule":998,"name":"Unrelated Quiz","timeopen":0,"timeclose":0,"timelimit":0,"attempts":0,"grade":10,"sumgrades":10}]}
        """

    static let attempts = """
        {"attempts":[{"id":1,"attempt":1,"state":"finished","timestart":1795215540,"timefinish":1795215600,"sumgrades":"15.00000",
          "layout":"1,2,0","questions":"must never appear"}]}
        """

    static let events = """
        {"events":[
          {"id":1,"name":"Assignment 1 is due","course":{"id":9001},"modulename":"assign","instance":7,"eventtype":"due","timesort":1795215540,
           "timestart":1795215540,"overdue":false,"url":"\(site)/mod/assign/view.php?id=302","action":{"name":"Add submission","actionable":true},"description":""},
          {"id":2,"name":"Unrelated Event","course":{"id":9100},"timesort":1795215540},
          {"id":3,"name":"No course","timesort":1795215540}],"firstid":1,"lastid":3}
        """

    static let notifications = """
        {"notifications":[
          {"id":1,"subject":"New grade","fullmessagehtml":"<p>You have a mark</p>","timecreated":1795215540,"read":false,
           "contexturl":"\(site)/mod/assign/view.php?id=302","contexturlname":"Assignment 1","component":"mod_assign","eventtype":"assign_notification"},
          {"id":2,"subject":"Forum","fullmessage":"Text","timecreated":1795215540,"read":true,"timeread":1795215600,
           "customdata":"{\\"courseid\\":9002}","contexturl":"\(site)/mod/forum/discuss.php?d=5"},
          {"id":3,"subject":"Unrelated Secret Course: aviso","fullmessage":"x","timecreated":1795215540,"contexturl":"\(site)/course/view.php?id=9100"},
          {"id":4,"subject":"No context","fullmessage":"y","timecreated":1795215540}],"unreadcount":1}
        """

    static let forums = """
        [{"id":60,"course":9001,"cmid":305,"name":"Forum for questions","type":"general","intro":"<p>Questions</p>","numdiscussions":2},
         {"id":61,"course":9100,"cmid":997,"name":"Unrelated Forum","type":"general","intro":""}]
        """

    static let discussions = """
        {"discussions":[{"id":700,"discussion":70,"name":"Question","subject":"Question about unit 1","userfullname":"Example Teacher","created":1795215540,
          "timemodified":1795215600,"usermodifiedfullname":"Example Student","numreplies":1,"numunread":0,"pinned":false,"message":"<p>How?</p>"}]}
        """

    static func posts(course: Int) -> String {
        """
        {"posts":[{"id":700,"subject":"Question about unit 1","message":"<p>See <a href=\\"\(site)/webservice/pluginfile.php/503/mod_forum/post/700/a.pdf?token=\(fakeToken)\\">this</a></p>",
          "author":{"id":5,"fullname":"Example Teacher"},"timecreated":1795215540,"parentid":0,"unread":false,
          "attachments":[{"filename":"a.pdf","filesize":5,"url":"\(site)/pluginfile.php/503/mod_forum/attachment/700/a.pdf"}]}],
         "forumid":60,"courseid":\(course)}
        """
    }

    static let conversations = """
        {"conversations":[
          {"id":80,"name":"","subname":null,"type":1,"membercount":2,"unreadcount":1,"isread":false,
           "members":[{"id":5,"fullname":"Example Teacher"}],"messages":[{"id":1,"useridfrom":5,"text":"<p>Hello</p>","timecreated":1795215540}]},
          {"id":81,"name":"Group A","subname":"Example Module A","type":2,"membercount":20,"members":[],"messages":[]},
          {"id":82,"name":"Group B","subname":"Unrelated Secret Course","type":2,"membercount":20,"members":[],"messages":[]}]}
        """

    static let conversationMessages = """
        {"id":80,"members":[{"id":5,"fullname":"Example Teacher"},{"id":1001,"fullname":"Test User"}],
         "messages":[{"id":2,"useridfrom":1001,"text":"<p>Thanks</p>","timecreated":1795215600},{"id":1,"useridfrom":5,"text":"<p>Hello</p>","timecreated":1795215540}]}
        """

    static let grades = """
        {"usergrades":[{"courseid":9001,"userid":1001,"gradeitems":[
          {"id":1,"itemname":"Assignment 1","itemtype":"mod","itemmodule":"assign","cmid":302,"graderaw":8.5,"gradeformatted":"8,50",
           "grademin":0,"grademax":10,"rangeformatted":"0–10","percentageformatted":"85,00 %","weightformatted":"50,00 %",
           "feedback":"<p>Good</p>","gradedategraded":1795215540},
          {"id":2,"itemname":null,"itemtype":"course","gradeformatted":"-","grademin":0,"grademax":10}]}]}
        """

    static let users = """
        [{"id":1001,"fullname":"Test User","email":"user@example.test","phone1":"+1 212 555 0100","address":"1 Example Street","city":"Springfield",
          "customfields":[{"type":"text","value":"Example Venue","displayvalue":"Example Venue","name":"Example field","shortname":"example_field"}]}]
        """
}

func fullTransport() throws -> FakeTransport {
    FakeTransport([
        "core_webservice_get_site_info": [.body(try fixture("site-info"))],
        "core_enrol_get_users_courses": [.body(try fixture("users-courses"))],
        "core_course_get_contents": [json(Answers.contents)],
        "core_course_get_contents|courseid=9002": [json(Answers.tutorialContents)],
        "mod_assign_get_assignments": [json(Answers.assignments)],
        "mod_assign_get_submission_status": [json(Answers.submissionStatus)],
        "mod_quiz_get_quizzes_by_courses": [json(Answers.quizzes)],
        "mod_quiz_get_user_attempts": [json(Answers.attempts)],
        "core_calendar_get_action_events_by_timesort": [json(Answers.events)],
        "message_popup_get_popup_notifications": [json(Answers.notifications)],
        "mod_forum_get_forums_by_courses": [json(Answers.forums)],
        "mod_forum_get_forum_discussions": [json(Answers.discussions)],
        "mod_forum_get_discussion_posts": [json(Answers.posts(course: 9001))],
        "core_message_get_conversations": [json(Answers.conversations)],
        "core_message_get_conversation_messages": [json(Answers.conversationMessages)],
        "gradereport_user_get_grade_items": [json(Answers.grades)],
        "core_user_get_users_by_field": [json(Answers.users)],
    ])
}

func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("moodle-mcp-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func tools(_ transport: FakeTransport, folder: URL? = nil) -> MoodleTools {
    testTools(
        MoodleSession(client: makeClient(transport), scope: CourseScope(allowed: [9001, 9002])),
        folder: folder ?? scratchFolder())
}

func call(_ tools: MoodleTools, _ name: String, _ arguments: [String: Value] = [:]) async -> (text: String, isError: Bool) {
    let result = await tools.handle(.init(name: name, arguments: arguments))
    return (result.text, result.isError)
}

@Suite("Every tool")
struct EveryToolTests {

    static let calls: [(String, [String: Value])] = [
        (ToolCatalog.statusName, [:]), (ToolCatalog.coursesName, [:]),
        (ToolCatalog.courseContentsName, ["courseid": .int(9001)]),
        (ToolCatalog.assignmentsName, [:]), (ToolCatalog.quizzesName, [:]),
        (ToolCatalog.eventsName, ["from_date": .string("2026-11-01"), "to_date": .string("2026-12-31")]),
        (ToolCatalog.notificationsName, [:]), (ToolCatalog.forumsName, [:]),
        (ToolCatalog.forumDiscussionsName, ["forumid": .int(60)]),
        (ToolCatalog.discussionPostsName, ["discussionid": .int(70)]),
        (ToolCatalog.conversationsName, [:]), (ToolCatalog.conversationGetName, ["conversationid": .int(80)]),
        (ToolCatalog.gradesName, ["courseid": .int(9001)]), (ToolCatalog.profileName, [:]),
    ]

    @Test("Every read tool answers, without the token, token=, the private key or another course")
    func cleanAnswers() async throws {
        let tools = tools(try fullTransport())
        for (name, arguments) in Self.calls {
            let (text, isError) = await call(tools, name, arguments)
            #expect(!isError, "\(name): \(text)")
            #expect(!text.contains(fakeToken), "\(name)")
            #expect(!text.contains("token="), "\(name)")
            #expect(!text.lowercased().contains("userprivateaccesskey"), "\(name)")
            #expect(!text.contains("Ajen"), "\(name) shows another course")
            #expect(!text.contains("9100"), "\(name) shows another course id")
        }
    }

    @Test("The calls above reach every tool of the catalogue but the download and the folder choice, which have their own tests")
    func catalogueComplete() {
        #expect(Set(Self.calls.map(\.0)).union([ToolCatalog.fileDownloadName, "moodle_choose_folder"]) == Set(ToolCatalog.all().map(\.name)))
        #expect(Self.calls.count == Set(Self.calls.map(\.0)).count)
    }

    @Test("moodle_status reports the site, the user, the allowed courses and what the site withholds")
    func status() async throws {
        let (text, isError) = await call(tools(try fullTransport()), ToolCatalog.statusName)
        #expect(!isError, "\(text)")
        let report = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(report["token_valid"] as? Bool == true)
        #expect(report["moodle_release"] as? String == "4.5 (Build: 20240101)")
        #expect(report["userid"] as? Int == 1001)
        #expect(report["name"] as? String == "Test User")
        #expect(report["allowed_course_count"] as? Int == 2)
        #expect(report["missing_functions"] as? [String] == [])
        #expect(report["server_version"] as? String == MoodleMCPServer.version)
    }
}

@Suite("moodle_list_course_contents and moodle_download_file")
struct CourseToolTests {

    @Test("Modules carry type, completion, dates and token-free file URLs")
    func contents() async throws {
        ClockZone.use(TimeZone(identifier: "Europe/Berlin"))
        let (text, _) = await call(tools(try fullTransport()), ToolCatalog.courseContentsName, ["courseid": .int(9001)])
        #expect(text.contains("\"state\" : \"complete\""))
        #expect(text.contains("\"local\" : \"Friday 20 November 2026, 23:59\""))
        #expect(text.contains("Unit%201.pdf?forcedownload=1\""))
        #expect(text.contains("Welcome & guide (https://x.test/guide)"))
    }

    @Test("A course outside the list is refused before any request")
    func refusedBeforeRequest() async throws {
        let transport = try fullTransport()
        let (text, isError) = await call(tools(transport), ToolCatalog.courseContentsName, ["courseid": .int(9100)])
        #expect(isError)
        #expect(text.hasPrefix("COURSE_NOT_ALLOWED"))
        #expect(await transport.sent.isEmpty)
    }

    @Test("A file of the course is saved straight into the chosen folder; the token goes only to the download")
    func download() async throws {
        let transport = try fullTransport()
        await transport.setFile("/webservice/pluginfile.php/501/mod_resource/content/1/Unit 1.pdf", Data("PDF".utf8))
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let tools = tools(transport, folder: root)
        let url = Redaction.stripToken(from: Answers.tokenURL)
        let (text, isError) = await call(tools, ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(!isError, "\(text)")
        let saved = root.appendingPathComponent("Unit 1.pdf")
        #expect(try Data(contentsOf: saved) == Data("PDF".utf8))
        #expect(text.contains("\"sha256\" : \"\(pdfSHA256)\""))
        #expect(!text.contains(fakeToken))
        let fetched = try #require(await transport.downloads.first)
        #expect(URLComponents(url: fetched, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "token" && $0.value == fakeToken } == true)

        #expect(text.contains("\"name\" : \"Unit 1.pdf\""))
        #expect(text.contains("\"path\" : \"\(saved.path)\""))
        #expect(text.contains("\"fullname\" : \"Example Module A\""))

        let (again, _) = await call(tools, ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(again.contains("\"name\" : \"Unit 1 2.pdf\""))
        #expect(try Data(contentsOf: root.appendingPathComponent("Unit 1 2.pdf")) == Data("PDF".utf8))
    }

    @Test("A different file under the same name gets a numbered name; nothing is overwritten")
    func downloadNeverOverwrites() async throws {
        let transport = try fullTransport()
        await transport.setFile("/webservice/pluginfile.php/501/mod_resource/content/1/Unit 1.pdf", Data("PDF".utf8))
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("ODF".utf8).write(to: root.appendingPathComponent("Unit 1.pdf"))
        let url = Redaction.stripToken(from: Answers.tokenURL)
        let (text, isError) = await call(
            tools(transport, folder: root), ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(!isError, "\(text)")
        #expect(try Data(contentsOf: root.appendingPathComponent("Unit 1.pdf")) == Data("ODF".utf8))
        #expect(try Data(contentsOf: root.appendingPathComponent("Unit 1 2.pdf")) == Data("PDF".utf8))
        #expect(text.contains("\"name\" : \"Unit 1 2.pdf\""))
    }

    @Test("A file of the course that is itself JSON, too long to be an error answer, is saved")
    func downloadLongJSONFile() async throws {
        let transport = try fullTransport()
        let body = Data(("{\"error\":\"" + String(repeating: "x", count: MoodleClient.errorBodyLimit) + "\"}").utf8)
        await transport.setFile("/webservice/pluginfile.php/501/mod_resource/content/1/data.json", body)
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = "https://moodle.example.test/webservice/pluginfile.php/501/mod_resource/content/1/data.json"
        let (text, isError) = await call(
            tools(transport, folder: root), ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(!isError, "\(text)")
        #expect(try Data(contentsOf: root.appendingPathComponent("data.json")) == body)
        #expect(text.contains("\"size_bytes\" : \(body.count)"))
    }

    @Test("A file of another course, another host or not a pluginfile is refused without downloading",
          arguments: [
            "https://moodle.example.test/webservice/pluginfile.php/999/mod_resource/content/1/x.pdf",
            "https://evil.example.test/webservice/pluginfile.php/501/mod_resource/content/1/x.pdf",
            "https://moodle.example.test/mod/resource/view.php?id=301",
            "http://moodle.example.test/webservice/pluginfile.php/501/mod_resource/content/1/x.pdf",
          ])
    func downloadRefused(url: String) async throws {
        let transport = try fullTransport()
        let (text, isError) = await call(tools(transport), ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(isError, "\(text)")
        #expect(await transport.downloads.isEmpty)
    }

    @Test("A refused download (JSON error body) is not saved")
    func downloadErrorBody() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = "https://moodle.example.test/webservice/pluginfile.php/501/mod_resource/content/1/missing.pdf"
        let (text, isError) = await call(tools(try fullTransport(), folder: root), ToolCatalog.fileDownloadName,
                                         ["courseid": .int(9001), "url": .string(url)])
        #expect(isError && text.hasPrefix("MOODLE_EXCEPTION"), "\(text)")
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("missing.pdf").path))
    }

    @Test("The download is written straight into the chosen folder, and a refusal leaves nothing there")
    func downloadWritesOnlyInTheChosenFolder() async throws {
        let transport = try fullTransport()
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = "https://moodle.example.test/webservice/pluginfile.php/501/mod_resource/content/1/missing.pdf"
        let (text, isError) = await call(
            tools(transport, folder: root), ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(isError, "\(text)")
        #expect(await transport.downloadFolders.map(\.path) == [root.path])
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test("With no folder chosen nothing is asked of the site, and the error and the status name the tool that opens the panel")
    func downloadWithoutAFolder() async throws {
        let transport = try fullTransport()
        let session = MoodleSession(client: makeClient(transport), scope: CourseScope(allowed: [9001]))
        let tools = MoodleTools(session: session, folders: ChosenFolders(paths: [], canWrite: true))
        let (text, isError) = await call(
            tools, ToolCatalog.fileDownloadName,
            ["courseid": .int(9001), "url": .string(Redaction.stripToken(from: Answers.tokenURL))])
        #expect(isError && text.contains(ChosenFolders.noneChosen(prefix: "moodle")), "\(text)")
        #expect(await transport.downloads.isEmpty)
        let (status, _) = await call(tools, ToolCatalog.statusName)
        #expect(status.contains("No folder is chosen yet") && status.contains("moodle_choose_folder"))
    }

    @Test("A refusal by macOS says what to do about the folder")
    func refusedFolder() {
        let folders = ChosenFolders(paths: ["/Users/user/Work"], canWrite: true)
        let inside = MoodleTools.refusal(of: URL(filePath: "/Users/user/Work/a.pdf"), folders: folders).message
        #expect(inside.contains("Files & Folders") && !inside.contains("moodle_choose_folder"))
        let outside = MoodleTools.refusal(of: URL(filePath: "/Users/user/Other/a.pdf"), folders: folders).message
        #expect(outside.contains("moodle_choose_folder"))
    }

    @Test("A file of another allowed course is refused under this course's id, without downloading")
    func downloadOfAnotherAllowedCourse() async throws {
        let transport = try fullTransport()
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = "https://moodle.example.test/webservice/pluginfile.php/601/mod_resource/content/1/guide.pdf"
        await transport.setFile("/webservice/pluginfile.php/601/mod_resource/content/1/guide.pdf", Data("PDF".utf8))
        let (text, isError) = await call(
            tools(transport, folder: root), ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(url)])
        #expect(isError && text.contains("that file does not belong to a module of course 9001"), "\(text)")
        #expect(await transport.downloads.isEmpty)
        let (own, ownError) = await call(
            tools(transport, folder: root), ToolCatalog.fileDownloadName, ["courseid": .int(9002), "url": .string(url)])
        #expect(!ownError, "\(own)")
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("guide.pdf").path))
    }

    @Test("A JSON body up to errorBodyLimit is checked for Moodle's error answer; one byte more is the file")
    func errorBodyBoundary() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        func errorAnswer(length: Int) -> Data {
            let start = #"{"error":"no","errorcode":"nopermissions","pad":""#
            return Data((start + String(repeating: "x", count: length - start.utf8.count - 2) + #""}"#).utf8)
        }
        let atLimit = errorAnswer(length: MoodleClient.errorBodyLimit)
        #expect(atLimit.count == MoodleClient.errorBodyLimit)
        await #expect(throws: MoodleError.moodleException(errorCode: "nopermissions", message: "no")) {
            _ = try await deliver(atLimit, contentType: "application/json", into: folder)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)

        let past = errorAnswer(length: MoodleClient.errorBodyLimit + 1)
        let part = try await deliver(past, contentType: "application/json", into: folder)
        #expect(try Data(contentsOf: part) == past)
        #expect(part.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL)
        #expect(part.lastPathComponent.hasPrefix(".moodle-mcp-") && part.pathExtension == "part")
    }

    @Test("A status other than 200 is refused before any file exists")
    func statusRefusedBeforeFile() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        await #expect(throws: MoodleError.httpStatus(404)) {
            _ = try await deliver(Data("PDF".utf8), status: 404, contentType: "application/pdf", into: folder)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test("A module added since the course's contents were cached is found by asking Moodle again")
    func downloadRefreshesOnAMiss() async throws {
        let transport = FakeTransport([
            "core_webservice_get_site_info": [.body(try fixture("site-info"))],
            "core_enrol_get_users_courses": [.body(try fixture("users-courses"))],
            "core_course_get_contents": [json("[]"), json(Answers.contents)],
        ])
        await transport.setFile("/webservice/pluginfile.php/501/mod_resource/content/1/Unit 1.pdf", Data("PDF".utf8))
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let (text, isError) = await call(
            tools(transport, folder: root), ToolCatalog.fileDownloadName,
            ["courseid": .int(9001), "url": .string(Redaction.stripToken(from: Answers.tokenURL))])
        #expect(!isError, "\(text)")
        let asked = await transport.sent.filter { $0.fields["wsfunction"] == "core_course_get_contents" }
        #expect(asked.count == 2)
    }

    @Test("Names cannot climb out of the folder")
    func safeNames() {
        #expect(MoodleTools.safeName("../../etc/passwd") == "_.._etc_passwd")
        #expect(MoodleTools.safeName("...") == nil)
        #expect(MoodleTools.safeName("a/b:c") == "a_b_c")
    }
}

@Suite("Assignments, quizzes, events")
struct ActivityToolTests {

    @Test("Assignments show dates, intro as text, submission and grade; scales have no maximum")
    func assignments() async throws {
        let (text, _) = await call(tools(try fullTransport()), ToolCatalog.assignmentsName, [:])
        #expect(text.contains("\"intro\" : \"Entrega el informe\""))
        #expect(text.contains("\"status\" : \"submitted\""))
        #expect(text.contains("\"display\" : \"8,50 / 10,00\""))
        #expect(text.contains("\"cutoff\" : null"))
        #expect(text.contains("\"max_grade\" : null"))
    }

    @Test("Quizzes scale attempt grades and never pass on question data")
    func quizzes() async throws {
        let (text, _) = await call(tools(try fullTransport()), ToolCatalog.quizzesName, [:])
        #expect(text.contains("\"grade\" : 7.5"))
        #expect(text.contains("\"attempts_allowed\" : 2"))
        #expect(!text.contains("must never appear"))
        #expect(!text.contains("layout"))
    }

    @Test("Events of other courses or of no course are dropped")
    func events() async throws {
        let (text, _) = await call(tools(try fullTransport()), ToolCatalog.eventsName, [:])
        #expect(text.contains("Assignment 1 is due"))
        #expect(!text.contains("No course"))
        #expect(text.contains("\"course\" : \"Example Module A\""))
    }

    @Test("Date arguments are in this Mac's time zone unless they carry an offset")
    func dateArguments() throws {
        ClockZone.use(TimeZone(identifier: "Europe/Berlin"))
        #expect(try DateArgument.parse("2026-11-20T23:59", name: "x") == 1_795_215_540)
        #expect(try DateArgument.parse("2026-11-20T23:59:00+01:00", name: "x") == 1_795_215_540)
        #expect(try DateArgument.parse("2026-06-15T09:05", name: "x") == 1_781_507_100)
        #expect(throws: MoodleError.self) { try DateArgument.parse("2026-02-30", name: "x") }
        #expect(throws: MoodleError.self) { try DateArgument.parse("tomorrow", name: "x") }
    }
}

@Suite("Forums, conversations, notifications")
struct CommunicationToolTests {

    @Test("A forum of another course is refused")
    func forumRefused() async throws {
        let (text, isError) = await call(tools(try fullTransport()), ToolCatalog.forumDiscussionsName, ["forumid": .int(61)])
        #expect(isError)
        #expect(!text.contains("Unrelated"))
    }

    @Test("Posts of another course are refused even though Moodle answered")
    func postsRefused() async throws {
        let replies = FakeTransport(["mod_forum_get_discussion_posts": [json(Answers.posts(course: 9100))]])
        let (text, isError) = await call(tools(replies), ToolCatalog.discussionPostsName, ["discussionid": .int(70)])
        #expect(isError)
        #expect(!text.contains("Teacher"))
        #expect(text.contains("Call moodle_list_forum_discussions."))
    }

    @Test("Posts come as plain text with links, HTML apart, attachments without token")
    func posts() async throws {
        let (text, _) = await call(tools(try fullTransport()), ToolCatalog.discussionPostsName, ["discussionid": .int(70)])
        #expect(text.contains("See this (https://moodle.example.test/webservice/pluginfile.php/503/mod_forum/post/700/a.pdf)"))
        #expect(text.contains("\"message_html\""))
    }

    @Test("Group conversations of other courses are dropped; a hidden one cannot be opened")
    func conversations() async throws {
        let transport = try fullTransport()
        let (list, _) = await call(tools(transport), ToolCatalog.conversationsName, [:])
        #expect(list.contains("Group A") && !list.contains("Group B"))
        let (hidden, isError) = await call(tools(transport), ToolCatalog.conversationGetName, ["conversationid": .int(82)])
        #expect(isError, "\(hidden)")
        let (messages, _) = await call(tools(transport), ToolCatalog.conversationGetName, ["conversationid": .int(80)])
        #expect(messages.contains("\"from_you\" : true") && messages.contains("Example Teacher"))
    }

    @Test("A site with messaging turned off says so")
    func messagingDisabled() async throws {
        let transport = FakeTransport([
            "core_webservice_get_site_info": [.body(try fixture("site-info"))],
            "core_enrol_get_users_courses": [.body(try fixture("users-courses"))],
            "core_message_get_conversations": [json(#"{"exception":"moodle_exception","errorcode":"disabled","message":"Messaging is disabled"}"#)],
        ])
        let (text, isError) = await call(tools(transport), ToolCatalog.conversationsName, [:])
        #expect(isError && text.hasPrefix("MESSAGING_DISABLED"))
    }

    @Test("Notifications are attributed to allowed courses; the rest only counted")
    func notifications() async throws {
        let (text, _) = await call(tools(try fullTransport()), ToolCatalog.notificationsName, [:])
        #expect(text.contains("New grade"))
        #expect(text.contains("\"courseid\" : 9002"))
        #expect(!text.contains("No context"))
        #expect(text.hasPrefix("2 of these notifications belong to no allowed course, or to none that can be told, and are never shown.\n\n"))
    }

    @Test("No forbidden function is ever sent by any tool")
    func nothingForbiddenSent() async throws {
        let transport = try fullTransport()
        let tools = tools(transport)
        for (name, arguments) in EveryToolTests.calls { _ = await call(tools, name, arguments) }
        for sent in await transport.sent {
            let function = sent.fields["wsfunction"] ?? ""
            #expect(WebServiceFunction(rawValue: function) != nil, "\(function)")
            #expect(!ForbiddenFunctions.matches(function), "\(function)")
        }
    }
}

@Suite("Grades and profile")
struct PersonalToolTests {

    @Test("Grades list items with formatted grade, range and feedback text")
    func grades() async throws {
        let transport = try fullTransport()
        let (text, _) = await call(tools(transport), ToolCatalog.gradesName, ["courseid": .int(9001)])
        #expect(text.contains("\"percentage\" : \"85,00 %\""))
        #expect(text.contains("\"feedback\" : \"Good\""))
        #expect(text.contains("\"name\" : \"Course total\""))
        let request = await transport.sent.first { $0.fields["wsfunction"] == "gradereport_user_get_grade_items" }
        #expect(request?.fields["userid"] == "1001")
    }

    @Test("The profile returns custom fields and city, nothing else")
    func profile() async throws {
        let transport = try fullTransport()
        let (text, _) = await call(tools(transport), ToolCatalog.profileName, [:])
        #expect(text.contains("example_field") && text.contains("Springfield"))
        #expect(!text.contains("@") && !text.contains("555 0100") && !text.contains("Calle"))
        let request = await transport.sent.first { $0.fields["wsfunction"] == "core_user_get_users_by_field" }
        #expect(request?.fields["field"] == "id" && request?.fields["values[0]"] == "1001")
    }
}

@Suite("HTML to text")
struct HTMLTextTests {

    @Test("Links are kept, entities decoded, blocks become lines")
    func convert() {
        let text = HTMLText.plain("<h3>Title</h3><p>One&nbsp;&amp; <a href=\"https://a.test/b\">dos</a></p><ul><li>a</li><li>b</li></ul>Ok&#x3F;")
        #expect(text == "Title\n\nOne & dos (https://a.test/b)\n\n- a\n- b\nOk?")
    }
}

let pdfSHA256 = "1d393b0081b632c54654eb08c345ff76b92ae4efe0768b4c0f64b9ebbe920492"
