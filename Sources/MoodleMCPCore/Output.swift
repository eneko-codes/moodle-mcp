import Foundation

enum Output {
    static func json<T: Encodable>(_ value: T) throws(MoodleError) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value), let text = String(data: data, encoding: .utf8) else {
            throw .unexpectedResponse("the answer could not be rendered.")
        }
        return Redaction.scrub(text)
    }

    static func text(_ value: Out) -> String {
        (try? json(value)) ?? "null"
    }
}

struct Answer: Sendable {
    var text: String
    var objects: [TouchedObject]
    var count: Int?

    init(_ text: String, objects: [TouchedObject], count: Int? = nil) {
        self.text = text
        self.objects = objects
        self.count = count
    }
}

struct StatusReport: Encodable {
    let server: String
    let serverVersion: String
    let binaryPath: String
    let site: String
    let tokenValid: Bool
    let error: String?
    let moodleRelease: String?
    let userid: Int?
    let name: String?
    let missingFunctions: [String]?
    let allowedCourseCount: Int
    let folders: String

    enum CodingKeys: String, CodingKey {
        case server, site, error, userid, name, folders
        case serverVersion = "server_version"
        case binaryPath = "binary_path"
        case tokenValid = "token_valid"
        case moodleRelease = "moodle_release"
        case missingFunctions = "missing_functions"
        case allowedCourseCount = "allowed_course_count"
    }
}
