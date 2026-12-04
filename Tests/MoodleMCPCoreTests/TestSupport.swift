import Foundation

@testable import MoodleMCPCore

/// A token that exists only in the tests.
let fakeToken = "FAKEtokenFAKEtoken0000"

struct FakeTokenStore: TokenStore {
    var token: String? = fakeToken
    func readToken() throws(MoodleError) -> String {
        guard let token else { throw .tokenMissing }
        return token
    }
}

/// Answers requests from a script, keyed by `wsfunction`, and records what was sent.
actor FakeTransport: HTTPTransport {
    enum Reply {
        case body(Data, status: Int = 200)
        case failure(URLError.Code)
    }

    struct Sent {
        let url: URL
        let fields: [String: String]
    }

    private var replies: [String: [Reply]]
    private(set) var sent: [Sent] = []

    init(_ replies: [String: [Reply]]) { self.replies = replies }

    func post(_ url: URL, body: Data) async throws -> (Data, Int) {
        let fields = Self.decode(body)
        sent.append(Sent(url: url, fields: fields))
        // A reply scripted for one course (`function|courseid=N`) wins over the generic one.
        let function = fields["wsfunction"] ?? url.lastPathComponent
        let specific = fields["courseid"].map { "\(function)|courseid=\($0)" }
        let key = specific.flatMap { replies[$0] == nil ? nil : $0 } ?? function
        guard var queue = replies[key], !queue.isEmpty else {
            return (Data(#"{"exception":"x","errorcode":"unscripted","message":"no reply scripted"}"#.utf8), 200)
        }
        let reply = queue.count > 1 ? queue.removeFirst() : queue[0]
        replies[key] = queue
        switch reply {
        case .body(let data, let status): return (data, status)
        case .failure(let code): throw URLError(code)
        }
    }

    private(set) var downloads: [URL] = []
    /// The folder each download was written into, in order.
    private(set) var downloadFolders: [URL] = []
    var files: [String: Data] = [:]

    func setFile(_ path: String, _ data: Data) { files[path] = data }

    func get(_ url: URL, into directory: URL) async throws -> URL {
        downloads.append(url)
        downloadFolders.append(directory)
        if let data = files[url.path] { return try await deliver(data, contentType: "application/pdf", into: directory) }
        return try await deliver(
            Data(#"{"error":"not found","errorcode":"filenotfound"}"#.utf8), contentType: "application/json", into: directory)
    }

    static func decode(_ body: Data) -> [String: String] {
        var fields: [String: String] = [:]
        for pair in String(decoding: body, as: UTF8.self).split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                String($0).removingPercentEncoding ?? String($0)
            }
            fields[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return fields
    }
}

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: "json"))
    return try Data(contentsOf: url)
}

func json(_ text: String) -> FakeTransport.Reply { .body(Data(text.utf8)) }

/// Delivers `body` as URLSessionTransport does, through the same writer: the status and
/// Content-Type first, then the body in slices, into a part file in `directory`.
func deliver(_ body: Data, status: Int = 200, contentType: String?, into directory: URL) async throws -> URL {
    try await DownloadWriter.receive(into: directory) { writer in
        try writer.begin(status: status, contentType: contentType)
        var offset = 0
        while offset < body.count {
            let end = min(offset + 4096, body.count)
            try writer.append(body.subdata(in: offset..<end))
            offset = end
        }
    }
}

/// A folder under the temporary directory for a test's downloads, made only if a download
/// is written. No test may use the real `~/Downloads/moodle-mcp`.
func scratchDownloads() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("moodle-mcp-tests-downloads-\(UUID().uuidString)")
}

/// The only way the tests build `MoodleTools`: the downloads folder must be given.
func testTools(
    _ session: MoodleSession, downloads: URL, callTimeLimit: Duration = ToolCatalog.callTimeLimit,
    workBudget: Duration = ToolCatalog.workBudget
) -> MoodleTools {
    MoodleTools(
        session: session, binaryPath: "/Users/user/moodle-mcp", downloadsRoot: downloads,
        callTimeLimit: callTimeLimit, workBudget: workBudget)
}

let testSite = URL(string: "https://moodle.example.test")!

func makeClient(_ transport: FakeTransport, store: any TokenStore = FakeTokenStore()) -> MoodleClient {
    MoodleClient(
        siteURL: testSite, tokenStore: store, transport: transport,
        minimumInterval: .zero, retryDelay: .zero, sleep: { _ in })
}

func makeTools(_ transport: FakeTransport, allowed: Set<Int> = [9001, 9002]) -> MoodleTools {
    testTools(MoodleSession(client: makeClient(transport), scope: CourseScope(allowed: allowed)), downloads: scratchDownloads())
}

func standardTransport() throws -> FakeTransport {
    FakeTransport([
        "core_webservice_get_site_info": [.body(try fixture("site-info"))],
        "core_enrol_get_users_courses": [.body(try fixture("users-courses"))],
    ])
}

/// `#require` without importing Testing into every helper's signature.
import Testing
