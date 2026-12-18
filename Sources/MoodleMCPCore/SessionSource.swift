import Foundation
import Synchronization

public final class SessionSource: Sendable {
    private struct Loaded {
        var stamp: Date?
        var session: MoodleSession
    }

    private let configurationURL: URL?
    private let loaded: Mutex<Loaded>

    public init(fixed session: MoodleSession) {
        configurationURL = nil
        loaded = Mutex(Loaded(stamp: nil, session: session))
    }

    public init(configurationURL: URL) throws(MoodleError) {
        self.configurationURL = configurationURL
        let configuration = try Configuration.load(from: configurationURL)
        loaded = Mutex(
            Loaded(
                stamp: Self.stamp(of: configurationURL),
                session: MoodleMCPServer.makeSession(configuration: configuration)))
    }

    public var current: MoodleSession {
        guard let configurationURL else { return loaded.withLock { $0.session } }
        let stamp = Self.stamp(of: configurationURL)
        return loaded.withLock { held in
            guard stamp != held.stamp, let configuration = try? Configuration.load(from: configurationURL) else {
                return held.session
            }
            held = Loaded(stamp: stamp, session: MoodleMCPServer.makeSession(configuration: configuration))
            return held.session
        }
    }

    private static func stamp(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
