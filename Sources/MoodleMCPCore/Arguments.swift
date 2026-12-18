import Foundation

public final class Arguments {
    private let values: [String: Value]

    public private(set) var notices: [String] = []

    public init(_ values: [String: Value]?) {
        self.values = values ?? [:]
    }

    func refuseOthers(than allowed: [String]) throws(MoodleError) {
        let unknown = values.keys.filter { !allowed.contains($0) }.sorted()
        guard let first = unknown.first else { return }
        throw .unknownArgument(name: first, allowed: allowed.sorted())
    }

    private func given(_ name: String) -> Value? {
        guard let raw = values[name], !raw.isNull else { return nil }
        return raw
    }

    private func wholeNumber(_ name: String) throws(MoodleError) -> Int? {
        guard let raw = given(name) else { return nil }
        guard let number = raw.intValue else {
            throw .badArgument(name: name, reason: "a whole number was expected.")
        }
        return number
    }

    func int(_ name: String, default fallback: Int, in range: ClosedRange<Int>) throws(MoodleError) -> Int {
        guard let number = try wholeNumber(name) else { return fallback }
        return ToolStandard.clamp(number, to: range, argument: name, notices: &notices)
    }

    func optionalIdentifier(_ name: String) throws(MoodleError) -> Int? {
        guard let number = try wholeNumber(name) else { return nil }
        let range = ToolCatalog.identifierRange
        guard range.contains(number) else {
            throw .badArgument(
                name: name, reason: "a whole number from \(range.lowerBound) to \(range.upperBound) was expected.")
        }
        return number
    }

    func requiredIdentifier(_ name: String) throws(MoodleError) -> Int {
        guard let number = try optionalIdentifier(name) else { throw .missingArgument(name) }
        return number
    }

    func page(defaultLimit: Int, limits: ClosedRange<Int>) throws(MoodleError) -> (limit: Int, offset: Int) {
        (
            try int("limit", default: defaultLimit, in: limits),
            try int("offset", default: 0, in: ToolCatalog.offsetRange)
        )
    }

    func window() throws(MoodleError) -> (characterOffset: Int, maxCharacters: Int) {
        (
            try int("character_offset", default: 0, in: ToolCatalog.offsetRange),
            try int("max_characters", default: ToolCatalog.defaultMaxCharacters, in: ToolCatalog.maxCharactersRange)
        )
    }

    func optionalString(_ name: String) throws(MoodleError) -> String? {
        guard let raw = given(name) else { return nil }
        guard let text = raw.stringValue else {
            throw .badArgument(name: name, reason: "text was expected.")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func requiredString(_ name: String) throws(MoodleError) -> String {
        guard let text = try optionalString(name) else { throw .missingArgument(name) }
        return text
    }

    func optionalDate(_ name: String, endOfRange: Bool = false) throws(MoodleError) -> Int? {
        guard let text = try optionalString(name) else { return nil }
        return try DateArgument.parse(text, name: name, endOfRange: endOfRange)
    }
}
