import Foundation
import Testing

@testable import MoodleMCPCore

@Suite("Session source")
struct SessionSourceTests {
    @Test("A login made while the server runs is picked up by the next call")
    func picksUpANewConfiguration() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        let source = try SessionSource(configurationURL: url)
        #expect(await source.current.client.siteURL == Configuration.unconfiguredSite)

        var configuration = Configuration()
        configuration.siteURL = URL(string: "https://moodle.example.com/")
        configuration.account = "user"
        try configuration.save(to: url)
        #expect(await source.current.client.siteURL.host() == "moodle.example.com")
    }
}
