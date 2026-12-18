import Foundation
import MoodleMCPCore

do throws(MoodleError) {
    let command = try CommandLineInterface.parse(Array(CommandLine.arguments.dropFirst()))
    switch command {
    case .serve:
        try await MoodleMCPServer.run()
    case .selftest(let discover, let category):
        try await CommandLineInterface.selftest(discover: discover, category: category)
    case .login(let account):
        try await CommandLineInterface.login(account: account)
    case .importToken(let account):
        try await CommandLineInterface.importToken(account: account)
    case .help:
        print(CommandLineInterface.usage)
    }
} catch {
    Diagnostics.fatal(error)
    FileHandle.standardError.write(Data((Redaction.scrub(error.message) + "\n").utf8))
    exit(1)
}
