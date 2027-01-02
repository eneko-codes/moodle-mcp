import Foundation

public enum MoodleError: Error, Equatable, Sendable {
    case tokenInvalid
    case tokenMissing
    case tokenNeedsTrust(status: Int32)
    case keychainFailure(status: Int32)
    case functionForbidden(String)
    case courseNotAllowed(Int)
    case noAllowedCourses
    case moodleException(errorCode: String, message: String)
    case loginRefused(errorCode: String, message: String)
    case messagingDisabled
    case network(String)
    case httpStatus(Int)
    case unexpectedResponse(String)
    case configuration(String)
    case missingArgument(String)
    case badArgument(name: String, reason: String)
    case unknownArgument(name: String, allowed: [String])
    case timedOut(seconds: Int, writes: Bool)

    public var code: String {
        switch self {
        case .tokenInvalid: "TOKEN_INVALID"
        case .tokenMissing: "TOKEN_MISSING"
        case .tokenNeedsTrust: "TOKEN_NEEDS_TRUST"
        case .keychainFailure: "KEYCHAIN_FAILURE"
        case .functionForbidden: "FUNCTION_FORBIDDEN"
        case .courseNotAllowed: "COURSE_NOT_ALLOWED"
        case .noAllowedCourses: "NO_ALLOWED_COURSES"
        case .moodleException: "MOODLE_EXCEPTION"
        case .loginRefused: "LOGIN_REFUSED"
        case .messagingDisabled: "MESSAGING_DISABLED"
        case .network: "NETWORK"
        case .httpStatus: "HTTP_STATUS"
        case .unexpectedResponse: "UNEXPECTED_RESPONSE"
        case .configuration: "CONFIGURATION"
        case .missingArgument: "MISSING_ARGUMENT"
        case .badArgument: "BAD_ARGUMENT"
        case .unknownArgument: "UNKNOWN_ARGUMENT"
        case .timedOut: "TIMED_OUT"
        }
    }

    public var message: String {
        "\(code): \(detail)"
    }

    private var detail: String {
        switch self {
        case .tokenInvalid:
            return "Moodle refused the token: it expired, was revoked, or its service lacks access to a function. Run `\(MoodleTools.terminalCommand("login"))` in Terminal."
        case .tokenMissing:
            return """
                No Moodle token is stored in the Keychain. Run `\(MoodleTools.terminalCommand("login"))` in \
                Terminal (or `\(MoodleTools.terminalCommand("import-token"))` if one was stored by other means).
                """
        case .tokenNeedsTrust(let status):
            return """
                The Keychain holds the token but will not release it without a dialog \
                (OSStatus \(status)), and this program never shows one. Run \
                `\(MoodleTools.terminalCommand("import-token"))` once in Terminal so the item trusts this \
                program.
                """
        case .keychainFailure(let status):
            return "The Keychain returned OSStatus \(status)."
        case .functionForbidden(let name):
            return """
                '\(name)' is forbidden: it would start, open or change a quiz attempt, \
                submit, upload, post, send, mark as read or record a view. This program \
                only reads, and never calls it.
                """
        case .courseNotAllowed(let id):
            return """
                Course \(id) is not in the allowed course list. Only the courses confirmed \
                with `moodle-mcp selftest --discover` can be read; call moodle_list_courses for \
                their ids.
                """
        case .noAllowedCourses:
            return """
                The allowed course list is empty. Run `moodle-mcp selftest --discover` in \
                Terminal to choose the courses.
                """
        case .moodleException(let errorCode, let message):
            return "Moodle refused the request (\(Self.quoted(errorCode))): \(Self.quoted(message))"
        case .loginRefused(let errorCode, let message):
            return "Moodle refused the login (\(Self.quoted(errorCode))): \(Self.quoted(message))"
        case .messagingDisabled:
            return """
                This Moodle site has internal messaging turned off, so there are no \
                conversations to read. This is the site's setting, not a fault here.
                """
        case .network(let reason):
            return "Could not reach Moodle: \(reason)"
        case .httpStatus(let status):
            return "Moodle answered HTTP \(status)."
        case .unexpectedResponse(let reason):
            return "Moodle's answer was not in the expected shape: \(reason)"
        case .configuration(let reason):
            return reason
        case .missingArgument(let name):
            return "Missing required argument '\(name)'."
        case .badArgument(let name, let reason):
            return "Argument '\(ToolStandard.echo(name))' is not valid: \(reason)"
        case .unknownArgument(let name, let allowed):
            let takes = allowed.isEmpty ? "This tool takes no arguments." : "It takes: \(allowed.joined(separator: ", "))."
            return "'\(ToolStandard.echo(name))' is not an argument of this tool. \(takes)"
        case .timedOut(let seconds, let writes):
            let effect =
                writes
                ? "The file may still have been saved: look in the folder chosen last, which moodle_status names, before trying again."
                : "Nothing was changed, because this tool only reads."
            return """
                The call did not finish within \(seconds) seconds and was abandoned. \(effect) \
                Moodle may be slow or not answering: ask for less (one courseid, a smaller \
                limit, a narrower date range), or call moodle_status to see whether the site \
                answers at all.
                """
        }
    }

    static let quotedWidth = 500

    private static func quoted(_ text: String) -> String {
        text.count > quotedWidth ? String(text.prefix(quotedWidth)) + "…" : text
    }

    func redacting(_ token: String) -> MoodleError {
        switch self {
        case .moodleException(let errorCode, let message):
            .moodleException(errorCode: errorCode, message: Redaction.scrub(message, token: token))
        case .loginRefused(let errorCode, let message):
            .loginRefused(errorCode: errorCode, message: Redaction.scrub(message, token: token))
        default: self
        }
    }

    var isTransient: Bool {
        switch self {
        case .network: true
        case .moodleException(let errorCode, _): errorCode == "servicenotavailable"
        case .httpStatus(let status): status == 502 || status == 503 || status == 504
        default: false
        }
    }
}
