import Foundation
import Synchronization

final class Subject: Sendable {
    private let held = Mutex<[TouchedObject]>([])
    var objects: [TouchedObject] { held.withLock { $0 } }
    func set(_ objects: [TouchedObject]) { held.withLock { $0 = objects } }
}

public struct MoodleTools: ToolHandler {
    @TaskLocal static var subject: Subject?

    let source: SessionSource
    var session: MoodleSession { source.current }
    private let binaryPath: String
    let downloadsRoot: URL
    let callTimeLimit: Duration
    let workBudget: Duration

    public init(
        session: MoodleSession, binaryPath: String = MoodleTools.currentBinaryPath,
        downloadsRoot: URL = MoodleTools.defaultDownloadsRoot,
        callTimeLimit: Duration = ToolCatalog.callTimeLimit, workBudget: Duration = ToolCatalog.workBudget
    ) {
        self.init(
            source: SessionSource(fixed: session), binaryPath: binaryPath, downloadsRoot: downloadsRoot,
            callTimeLimit: callTimeLimit, workBudget: workBudget)
    }

    public init(
        source: SessionSource, binaryPath: String = MoodleTools.currentBinaryPath,
        downloadsRoot: URL = MoodleTools.defaultDownloadsRoot,
        callTimeLimit: Duration = ToolCatalog.callTimeLimit, workBudget: Duration = ToolCatalog.workBudget
    ) {
        self.source = source
        self.binaryPath = binaryPath
        self.downloadsRoot = downloadsRoot
        self.callTimeLimit = callTimeLimit
        self.workBudget = workBudget
    }

    public static var defaultDownloadsRoot: URL {
        UserHome.url.appendingPathComponent("Downloads", isDirectory: true)
    }

    public static func terminalCommand(_ subcommand: String) -> String {
        "'" + currentBinaryPath.replacingOccurrences(of: "'", with: "'\\''") + "' " + subcommand
    }

    public static var currentBinaryPath: String {
        Bundle.main.executableURL?.resolvingSymlinksInPath().path ?? CommandLine.arguments[0]
    }

    public func handle(_ parameters: ToolCall) async -> ToolOutput {
        let started = ContinuousClock.now
        let subject = Subject()
        let outcome = await Self.$subject.withValue(subject) {
            await Deadline.run(within: callTimeLimit) {
                do throws(MoodleError) {
                    return Result<Answer, MoodleError>.success(
                        try await run(parameters.name, Arguments(parameters.arguments), started: started))
                } catch {
                    return .failure(error)
                }
            }
        }
        let result =
            outcome
            ?? .failure(
                .timedOut(
                    seconds: Int(callTimeLimit.components.seconds),
                    writes: ToolCatalog.writes(parameters.name)))
        switch result {
        case .success(let answer):
            return ToolOutput(
                text: session.client.redact(answer.text), objects: scrubbed(answer.objects), count: answer.count)
        case .failure(let error):
            Diagnostics.toolFailed(parameters.name, error: error, since: started)
            return ToolOutput(
                failure: Diagnostics.kind(of: error), text: session.client.redact(error.message),
                objects: scrubbed(subject.objects))
        }
    }

    private func scrubbed(_ objects: [TouchedObject]) -> [TouchedObject] {
        objects.map { object in
            TouchedObject(
                name: session.client.redact(object.name),
                identifier: object.identifier.map { session.client.redact($0) })
        }
    }

    func concerning(_ objects: TouchedObject...) {
        Self.subject?.set(objects)
    }

    func run(
        _ name: String, _ arguments: Arguments, started: ContinuousClock.Instant = .now
    ) async throws(MoodleError) -> Answer {
        guard let allowed = ToolCatalog.argumentNames(of: name) else {
            throw .badArgument(name: "name", reason: "no tool is called '\(ToolStandard.echo(name))'.")
        }
        try arguments.refuseOthers(than: allowed)
        let budget = Budget(started: started, work: workBudget)
        switch name {
        case ToolCatalog.statusName: return try await status()
        case ToolCatalog.coursesName: return try await courses(arguments)
        case ToolCatalog.courseContentsName: return try await courseContents(arguments)
        case ToolCatalog.fileDownloadName: return try await fileDownload(arguments)
        case ToolCatalog.assignmentsName: return try await assignments(arguments, budget: budget)
        case ToolCatalog.quizzesName: return try await quizzes(arguments, budget: budget)
        case ToolCatalog.eventsName: return try await events(arguments, budget: budget)
        case ToolCatalog.notificationsName: return try await notifications(arguments, budget: budget)
        case ToolCatalog.forumsName: return try await forums(arguments)
        case ToolCatalog.forumDiscussionsName: return try await forumDiscussions(arguments)
        case ToolCatalog.discussionPostsName: return try await discussionPosts(arguments)
        case ToolCatalog.conversationsName: return try await conversations(arguments)
        case ToolCatalog.conversationGetName: return try await conversation(arguments, budget: budget)
        case ToolCatalog.gradesName: return try await grades(arguments)
        case ToolCatalog.profileName: return try await profile(arguments)
        default: throw .badArgument(name: "name", reason: "no tool is called '\(ToolStandard.echo(name))'.")
        }
    }

    private func status() async throws(MoodleError) -> Answer {
        let scope = session.scope
        let report: StatusReport
        do {
            let info = try await session.siteInfo(refresh: true)
            report = StatusReport(
                server: MoodleMCPServer.name, serverVersion: MoodleMCPServer.version, binaryPath: binaryPath,
                site: session.client.siteURL.absoluteString, tokenValid: true, error: nil,
                moodleRelease: info.release, userid: info.userid, name: info.fullname,
                missingFunctions: info.missingFunctions, allowedCourseCount: scope.allowed.count)
        } catch {
            report = StatusReport(
                server: MoodleMCPServer.name, serverVersion: MoodleMCPServer.version, binaryPath: binaryPath,
                site: session.client.siteURL.absoluteString, tokenValid: false, error: error.message,
                moodleRelease: nil, userid: nil, name: nil, missingFunctions: nil,
                allowedCourseCount: scope.allowed.count)
        }
        return Answer(try Output.json(report), objects: [])
    }

    private func courses(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let page = try arguments.page(
            defaultLimit: ToolCatalog.defaultCourseLimit, limits: ToolCatalog.courseLimitRange)
        guard !session.scope.allowed.isEmpty else { throw .noAllowedCourses }
        let allowed = try await session.allowedCourses()
        let rows: [Out?] = allowed.map { course in
            .object([
                "id": .int(course.id), "fullname": course.fullname.map(Out.string) ?? .null,
                "shortname": course.shortname.map(Out.string) ?? .null,
            ])
        }
        let text = Rows.page(
            Array(rows.dropFirst(page.offset)), offset: page.offset, limit: page.limit, extent: .total(rows.count),
            things: "courses", notices: arguments.notices, render: Out.array)
        return Answer(text, objects: allowed.dropFirst(page.offset).prefix(page.limit).map(Self.object))
    }

    static func object(_ course: EnrolledCourse) -> TouchedObject {
        TouchedObject(name: course.fullname ?? course.shortname ?? "Course \(course.id)", identifier: String(course.id))
    }

    func courseNames() async throws(MoodleError) -> [Int: String] {
        Dictionary(
            uniqueKeysWithValues: try await session.allowedCourses().map { ($0.id, Self.object($0).name) })
    }

    func courseObject(_ courseID: Int) async throws(MoodleError) -> TouchedObject {
        try await session.course(courseID).map(Self.object)
            ?? TouchedObject(name: "Course \(courseID)", identifier: String(courseID))
    }
}

struct Budget: Sendable {
    let started: ContinuousClock.Instant
    let work: Duration

    var isSpent: Bool { ContinuousClock.now - started >= work }
}
