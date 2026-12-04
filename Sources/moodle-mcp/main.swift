import Foundation
import MoodleMCPCore

// Launcher only. Everything testable lives in MoodleMCPCore.
do throws(MoodleError) {
    let command = try CommandLineInterface.parse(Array(CommandLine.arguments.dropFirst()))
    switch command {
    case .serve:
        await MoodleMCPServer.run(configuration: try Configuration.load())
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
    // stderr, never stdout: in server mode stdout is the JSON-RPC stream. Exiting 0 would
    // be indistinguishable from a clean shutdown.
    Diagnostics.fatal(error)
    FileHandle.standardError.write(Data((Redaction.scrub(error.message) + "\n").utf8))
    exit(1)
}
