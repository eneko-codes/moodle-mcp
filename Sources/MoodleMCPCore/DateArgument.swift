import Foundation

public enum DateArgument {
    public static let help =
        "Accepts 2026-11-20 (a whole day in this Mac's time zone), 2026-11-20T09:00 (this Mac's time zone) or 2026-11-20T09:00:00+01:00."

    public static func parse(_ text: String, name: String, endOfRange: Bool = false) throws(MoodleError) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let pattern = #/^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2}))?(Z|[+-]\d{2}:\d{2})?)?$/#
        guard let match = trimmed.wholeMatch(of: pattern) else {
            throw .badArgument(name: name, reason: "'\(ToolStandard.echo(trimmed))' is not a date. \(help)")
        }
        var calendar = Calendar(identifier: .gregorian)
        if let offset = match.7 {
            guard let zone = timeZone(offset: String(offset)) else {
                throw .badArgument(name: name, reason: "'\(ToolStandard.echo(trimmed))' has no valid offset. \(help)")
            }
            calendar.timeZone = zone
        } else {
            calendar.timeZone = MoodleDate.timeZone
        }
        var components = DateComponents()
        components.year = Int(match.1)
        components.month = Int(match.2)
        components.day = Int(match.3)
        components.hour = match.4.flatMap { Int($0) } ?? 0
        components.minute = match.5.flatMap { Int($0) } ?? 0
        components.second = match.6.flatMap { Int($0) } ?? 0

        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        guard let date = calendar.date(from: components), sameFields(calendar.dateComponents(fields, from: date), components)
        else {
            throw .badArgument(
                name: name, reason: "'\(ToolStandard.echo(trimmed))' does not exist in this Mac's time zone or at that offset. \(help)")
        }
        let start = Int(date.timeIntervalSince1970)
        guard endOfRange else { return start }
        if match.4 == nil, let next = calendar.date(byAdding: .day, value: 1, to: date) {
            return Int(next.timeIntervalSince1970) - 1
        }
        return match.6 == nil ? start + 59 : start
    }

    private static func sameFields(_ read: DateComponents, _ written: DateComponents) -> Bool {
        read.year == written.year && read.month == written.month && read.day == written.day
            && read.hour == written.hour && read.minute == written.minute && read.second == written.second
    }

    private static func timeZone(offset: String) -> TimeZone? {
        if offset == "Z" { return TimeZone(secondsFromGMT: 0) }
        let sign = offset.hasPrefix("-") ? -1 : 1
        let parts = offset.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...14).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
        return TimeZone(secondsFromGMT: sign * (parts[0] * 3600 + parts[1] * 60))
    }
}
