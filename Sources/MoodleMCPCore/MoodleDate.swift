import Foundation
import Synchronization

public enum ClockZone {
    private static let chosen = Mutex<TimeZone?>(nil)

    public static var current: TimeZone { chosen.withLock { $0 } ?? TimeZone.autoupdatingCurrent }

    public static func use(_ zone: TimeZone?) { chosen.withLock { $0 = zone } }
}

public struct MoodleDate: Equatable, Sendable {
    public let iso: String
    public let local: String

    public static var timeZone: TimeZone { ClockZone.current }

    public init?(unixSeconds: Int?) {
        guard let unixSeconds, unixSeconds > 0 else { return nil }
        let date = Date(timeIntervalSince1970: TimeInterval(unixSeconds))
        let zone = Self.timeZone
        iso = date.formatted(Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: zone))
        local = date.formatted(
            Date.VerbatimFormatStyle(
                format:
                    "\(weekday: .wide) \(day: .twoDigits) \(month: .wide) \(year: .defaultDigits), \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
                locale: Locale(identifier: "en_US_POSIX"), timeZone: zone, calendar: Calendar(identifier: .gregorian)))
    }
}
