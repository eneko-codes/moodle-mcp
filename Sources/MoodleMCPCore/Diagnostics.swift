import Foundation

public enum Diagnostics {

    static func started(version: String) {
        emit("info", "started version=\(version)")
    }

    public static func fatal(_ error: Error) {
        emit("fatal", "exiting error=\(kind(of: error))")
    }

    static func toolFailed(_ name: String, error: Error, since start: ContinuousClock.Instant) {
        emit("error", "tool=\(identifier(name)) failed error=\(kind(of: error)) ms=\(milliseconds(since: start))")
    }

    static func request(_ function: String, attempt: Int, outcome: String, since start: ContinuousClock.Instant) {
        emit(
            "info",
            "wsfunction=\(identifier(function)) attempt=\(attempt) outcome=\(identifier(outcome)) ms=\(milliseconds(since: start))"
        )
    }

    static func identifier(_ raw: String) -> String {
        let isIdentifier =
            !raw.isEmpty && raw.utf8.count <= 80
            && raw.unicodeScalars.allSatisfy {
                ($0.value >= 97 && $0.value <= 122) || ($0.value >= 48 && $0.value <= 57) || $0 == "_"
            }
        return isIdentifier ? raw : "invalid"
    }

    static func kind(of error: Error) -> String {
        if Mirror(reflecting: error).displayStyle == .enum {
            return "\(type(of: error)).\(String(describing: error).prefix { $0 != "(" })"
        }
        let bridged = error as NSError
        return "\(bridged.domain)#\(bridged.code)"
    }

    static func line(_ level: String, _ event: String) -> String {
        let process = ProcessInfo.processInfo
        return "\(Date().formatted(.iso8601)) \(level) \(process.processName)[\(process.processIdentifier)] \(event)\n"
    }

    static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let elapsed = (ContinuousClock.now - start).components
        return Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000)
    }

    private static func emit(_ level: String, _ event: String) {
        try? FileHandle.standardError.write(contentsOf: Data(line(level, event).utf8))
    }
}
