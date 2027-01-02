import Foundation
import Synchronization
import Testing

@testable import MoodleMCPCore

final class LogLines: Sendable {
    private let held = Mutex<[String]>([])

    var lines: [String] { held.withLock { $0 } }

    @Sendable func append(_ line: String) {
        held.withLock { $0.append(line) }
    }
}

struct LeakingError: Error, CustomStringConvertible {
    let description: String
}

actor LeakingTransport: HTTPTransport {
    private let inner: FakeTransport
    private let failure: @Sendable (URL) -> any Error

    init(_ inner: FakeTransport, failure: @escaping @Sendable (URL) -> any Error) {
        self.inner = inner
        self.failure = failure
    }

    func post(_ url: URL, body: Data) async throws -> (Data, Int) {
        try await inner.post(url, body: body)
    }

    func get(_ url: URL, into directory: URL) async throws -> URL {
        throw failure(url)
    }
}

private let downloadURL = "https://moodle.example.test/pluginfile.php/501/mod_resource/content/1/Unit%201.pdf"

private func logged(
    _ transport: any HTTPTransport, folder: URL, log: LogLines
) -> MoodleTools {
    let client = MoodleClient(
        siteURL: testSite, tokenStore: FakeTokenStore(), transport: transport, minimumInterval: .zero,
        retryDelay: .zero, sleep: { _ in })
    return testTools(
        MoodleSession(client: client, scope: CourseScope(allowed: [9001, 9002])), folder: folder)
}

private func handle(
    _ name: String, _ arguments: [String: Value], on tools: MoodleTools, log: LogLines
) async throws -> [String: Value] {
    let handler = MoodleMCPServer.handler(tools: tools, log: log.append)
    let message = ["jsonrpc": Value.string("2.0"), "id": .int(1), "method": "tools/call",
        "params": .object(["_meta": ["io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": [:]], "name": .string(name), "arguments": .object(arguments)])]
    let reply = await handler.respond(to: String(decoding: try JSONEncoder().encode(Value.object(message)), as: UTF8.self))
    let text = try #require(reply)
    return try #require(try JSONDecoder().decode(Value.self, from: Data(text.utf8)).objectValue)
}

@Suite("The download address never leaves the client")
struct DownloadSecrecyTests {

    @Test("A transport error that quotes the address reaches no result, no error and no log line",
          arguments: [0, 1, 2])
    func leakingFailures(kind: Int) async throws {
        let fake = try fullTransport()
        let transport = LeakingTransport(fake) { url in
            switch kind {
            case 0: URLError(.networkConnectionLost, userInfo: [NSURLErrorFailingURLErrorKey: url, NSURLErrorFailingURLStringErrorKey: url.absoluteString])
            case 1: LeakingError(description: "failed \(url.absoluteString)")
            default: MoodleError.moodleException(errorCode: "x", message: "while fetching \(url.absoluteString)")
            }
        }
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = LogLines()
        let reply = try await handle(
            ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(downloadURL)],
            on: logged(transport, folder: root, log: log), log: log)
        let everything = String(decoding: try JSONEncoder().encode(Value.object(reply)), as: UTF8.self) + log.lines.joined()
        #expect(reply["result"]?.objectValue?["isError"]?.boolValue == true)
        #expect(!everything.contains(fakeToken))
        #expect(!everything.contains("token="))
        #expect(!everything.contains("webservice/pluginfile.php"))
        #expect(log.lines.count == 1)
    }

    @Test("A download that works returns and logs no address, and names the file and the course")
    func successLeaks() async throws {
        let fake = try fullTransport()
        await fake.setFile("/webservice/pluginfile.php/501/mod_resource/content/1/Unit 1.pdf", Data("PDF".utf8))
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = LogLines()
        let reply = try await handle(
            ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(downloadURL)],
            on: logged(fake, folder: root, log: log), log: log)
        let result = try #require(reply["result"]?.objectValue)
        #expect(result["isError"]?.boolValue == false)
        let text = try #require(result["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
        let everything = text + log.lines.joined()
        #expect(!everything.contains(fakeToken))
        #expect(!everything.contains("token="))
        #expect(!everything.contains("pluginfile"))
        let last = try #require(log.lines.last)
        let line = try #require(try JSONDecoder().decode(Value.self, from: Data(last.utf8)).objectValue)
        #expect(line["effect"]?.stringValue == "create")
        #expect(line["outcome"]?.stringValue == "done")
        let names = line["objects"]?.arrayValue?.compactMap { $0.objectValue?["name"]?.stringValue }
        #expect(names == ["Example Module A", "Unit 1.pdf"])
        #expect(line["objects"]?.arrayValue?.last?.objectValue?["identifier"]?.stringValue == root.appendingPathComponent("Unit 1.pdf").path)
    }

    @Test("A download that times out says so and what to do, without the address")
    func timedOutDownload() async throws {
        let transport = LeakingTransport(try fullTransport()) { _ in URLError(.timedOut) }
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = LogLines()
        let reply = try await handle(
            ToolCatalog.fileDownloadName, ["courseid": .int(9001), "url": .string(downloadURL)],
            on: logged(transport, folder: root, log: log), log: log)
        let text = try #require(reply["result"]?.objectValue?["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
        #expect(text.contains("the transfer timed out before the file arrived"))
        #expect(!text.contains("URLError"))
    }

    @Test("An address with a token that the caller passes is scrubbed from the error that echoes it")
    func callerAddress() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = LogLines()
        let reply = try await handle(
            ToolCatalog.fileDownloadName,
            ["courseid": .int(9001), "url": .string("not a url?token=\(fakeToken)")],
            on: logged(try fullTransport(), folder: root, log: log), log: log)
        let everything = String(decoding: try JSONEncoder().encode(Value.object(reply)), as: UTF8.self) + log.lines.joined()
        #expect(!everything.contains(fakeToken))
    }
}

@Suite("Every result names what it touched")
struct ObjectsTests {

    private func output(_ name: String, _ arguments: [String: Value] = [:]) async throws -> ToolOutput {
        await tools(try fullTransport()).handle(.init(name: name, arguments: arguments))
    }

    @Test("Each reading tool but the status returns the objects it touched, each with a name and an identifier")
    func everyToolNamesItsObjects() async throws {
        for (name, arguments) in EveryToolTests.calls {
            let result = try await output(name, arguments)
            #expect(!result.isError, "\(name)")
            if name == ToolCatalog.statusName {
                #expect(result.objects.isEmpty)
                continue
            }
            #expect(!result.objects.isEmpty, "\(name)")
            for object in result.objects {
                #expect(!object.name.isEmpty && object.identifier?.isEmpty == false, "\(name): \(object)")
            }
        }
    }

    @Test("The courses are named with their ids")
    func courses() async throws {
        let result = try await output(ToolCatalog.coursesName)
        #expect(result.objects == [
            TouchedObject(name: "Example Module A", identifier: "9001"),
            TouchedObject(name: "Example Seminar", identifier: "9002"),
        ])
    }

    @Test("A conversation is named by its members when it has no name of its own, and another course's group is not named")
    func conversations() async throws {
        let result = try await output(ToolCatalog.conversationsName)
        #expect(result.objects == [
            TouchedObject(name: "Example Teacher", identifier: "80"),
            TouchedObject(name: "Group A", identifier: "81"),
        ])
        #expect(!result.text.contains("Unrelated"))
    }

    @Test("A private conversation is shown whoever it is with, and the result says which kind it is")
    func privateConversations() async throws {
        let result = try await output(ToolCatalog.conversationGetName, ["conversationid": .int(80)])
        #expect(!result.isError)
        #expect(result.text.contains("\"conversation\" : \"Example Teacher\""))
        #expect(result.text.contains("\"type\" : \"individual\""))
        #expect(result.objects == [TouchedObject(name: "Example Teacher", identifier: "80")])
    }

    @Test("A forum, a discussion and a course are named beside their ids in the results that carry only ids")
    func namesBesideIds() async throws {
        let discussions = try await output(ToolCatalog.forumDiscussionsName, ["forumid": .int(60)])
        #expect(discussions.text.contains("\"forum\" : \"Forum for questions\""))
        #expect(discussions.text.contains("\"course\" : \"Example Module A\""))
        #expect(discussions.objects.first == TouchedObject(name: "Forum for questions", identifier: "60"))
        let posts = try await output(ToolCatalog.discussionPostsName, ["discussionid": .int(70)])
        #expect(posts.text.contains("\"discussion\" : \"Question about unit 1\""))
        #expect(posts.text.contains("\"forum\" : \"Forum for questions\""))
        #expect(posts.text.contains("\"course\" : \"Example Module A\""))
        let grades = try await output(ToolCatalog.gradesName, ["courseid": .int(9001)])
        #expect(grades.text.contains("\"course\" : \"Example Module A\""))
        let assignments = try await output(ToolCatalog.assignmentsName)
        #expect(assignments.text.contains("\"course\" : \"Example Module A\""))
    }

    @Test("A failure names the object it was about where it is known")
    func failureNamesTheObject() async throws {
        let result = try await output(
            ToolCatalog.fileDownloadName,
            ["courseid": .int(9001), "url": .string("https://moodle.example.test/webservice/pluginfile.php/999/mod_resource/content/1/x.pdf")])
        #expect(result.isError)
        #expect(result.failure == "MoodleError.badArgument")
        #expect(result.objects == [TouchedObject(name: "Example Module A", identifier: "9001")])
        let refused = try await output(ToolCatalog.gradesName, ["courseid": .int(9100)])
        #expect(refused.failure == "MoodleError.courseNotAllowed")
        #expect(refused.objects.isEmpty)
    }

    @Test("The log carries the name and the identifier of what a call read, and never its text")
    func logged() async throws {
        let log = LogLines()
        let reply = try await handle(
            ToolCatalog.discussionPostsName, ["discussionid": .int(70)],
            on: tools(try fullTransport()), log: log)
        #expect(reply["result"]?.objectValue?["isError"]?.boolValue == false)
        #expect(log.lines.count == 1)
        let line = try #require(try JSONDecoder().decode(Value.self, from: Data(log.lines[0].utf8)).objectValue)
        #expect(line["tool"]?.stringValue == ToolCatalog.discussionPostsName)
        #expect(line["effect"]?.stringValue == "read")
        #expect(line["object"]?.stringValue == "forum post")
        #expect(line["objects"]?.arrayValue?.first?.objectValue?["name"]?.stringValue == "Question about unit 1")
        #expect(!log.lines[0].contains("How?"))
        #expect(!log.lines[0].contains(fakeToken))
    }
}

@Suite("What the repository holds")
struct RepositoryContentTests {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test("The Keychain item keeps the name under which the stored token is found")
    func keychainServiceName() {
        #expect(Configuration.keychainService == "com.eneko.moodle-mcp")
        #expect(KeychainTokenStore(account: "user").service == "com.eneko.moodle-mcp")
    }

    @Test("The settings file is in the Application Support folder of the process, which the sandbox makes its own")
    func settingsFolder() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #expect(Configuration.defaultURL == support.appendingPathComponent("moodle-mcp/config.json"))
    }

    @Test("The sandbox grants the network, the folders the person chooses and the log folder, and nothing else")
    func entitlements() throws {
        let data = try Data(contentsOf: Self.root.appendingPathComponent("Resources/entitlements.plist"))
        let granted = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(Set(granted.keys) == [
            "com.apple.security.app-sandbox", "com.apple.security.network.client",
            "com.apple.security.files.user-selected.read-write",
            "com.apple.security.files.bookmarks.app-scope",
            "com.apple.security.temporary-exception.files.home-relative-path.read-write",
        ])
        #expect(
            granted["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String]
                == ["/Library/Logs/codes.eneko.mcp/"])
    }
}
