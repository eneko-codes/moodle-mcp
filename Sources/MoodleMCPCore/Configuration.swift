import Foundation

public struct Configuration: Codable, Equatable, Sendable {
    public var siteURL: URL?
    public var account: String?
    public var allowedCourseIDs: [Int]
    public var discoverCategoryID: Int?

    public static let keychainService = "com.eneko.moodle-mcp"

    static let unconfiguredSite = URL(string: "https://moodle.invalid")!

    public init(
        siteURL: URL? = nil, account: String? = nil, allowedCourseIDs: [Int] = [],
        discoverCategoryID: Int? = nil
    ) {
        self.siteURL = siteURL
        self.account = account
        self.allowedCourseIDs = allowedCourseIDs
        self.discoverCategoryID = discoverCategoryID
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        siteURL = try container.decodeIfPresent(URL.self, forKey: .siteURL)
        account = try container.decodeIfPresent(String.self, forKey: .account)
        allowedCourseIDs = try container.decodeIfPresent([Int].self, forKey: .allowedCourseIDs) ?? []
        discoverCategoryID = try container.decodeIfPresent(Int.self, forKey: .discoverCategoryID)
    }

    public static func parseSiteURL(_ text: String) throws(MoodleError) -> URL {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed), url.scheme == "https", url.host != nil, url.query == nil else {
            throw .badArgument(name: "site", reason: "expected the site's https:// address, such as https://moodle.example.org.")
        }
        return url
    }

    public var scope: CourseScope { CourseScope(allowed: Set(allowedCourseIDs)) }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("moodle-mcp/config.json")
    }

    public static func load(from url: URL = defaultURL) throws(MoodleError) -> Configuration {
        guard FileManager.default.fileExists(atPath: url.path) else { return Configuration() }
        var configuration: Configuration
        do {
            configuration = try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: url))
        } catch {
            throw .configuration("\(url.path) could not be read as configuration.")
        }
        if let site = configuration.siteURL {
            guard let checked = try? parseSiteURL(site.absoluteString) else {
                throw .configuration("siteURL in \(url.path) must be the site's https:// address.")
            }
            configuration.siteURL = checked
        }
        return configuration
    }

    public func save(to url: URL = defaultURL) throws(MoodleError) {
        let directory = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(self).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            throw .configuration("\(url.path) could not be written.")
        }
    }
}

public struct CourseScope: Equatable, Sendable {
    public let allowed: Set<Int>

    public init(allowed: Set<Int>) { self.allowed = allowed }

    public func contains(_ courseID: Int) -> Bool { allowed.contains(courseID) }

    public func validate(_ courseID: Int) throws(MoodleError) {
        guard !allowed.isEmpty else { throw .noAllowedCourses }
        guard allowed.contains(courseID) else { throw .courseNotAllowed(courseID) }
    }

    public func resolve(_ courseID: Int?) throws(MoodleError) -> [Int] {
        if let courseID {
            try validate(courseID)
            return [courseID]
        }
        guard !allowed.isEmpty else { throw .noAllowedCourses }
        return allowed.sorted()
    }
}
