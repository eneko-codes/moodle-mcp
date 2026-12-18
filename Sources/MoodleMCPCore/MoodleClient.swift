import Foundation

public enum FormParameter: Equatable, Sendable {
    case value(String, String)
    case list(String, [String])

    public static func int(_ name: String, _ value: Int) -> FormParameter { .value(name, String(value)) }
    public static func ints(_ name: String, _ values: [Int]) -> FormParameter { .list(name, values.map(String.init)) }

    var pairs: [(String, String)] {
        switch self {
        case .value(let name, let value): [(name, value)]
        case .list(let name, let values): values.enumerated().map { ("\(name)[\($0.offset)]", $0.element) }
        }
    }
}

enum FormEncoding {
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func encode(_ pairs: [(String, String)]) -> Data {
        let body = pairs.map { "\(escape($0.0))=\(escape($0.1))" }.joined(separator: "&")
        return Data(body.utf8)
    }

    static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }
}

public protocol HTTPTransport: Sendable {
    func post(_ url: URL, body: Data) async throws -> (Data, Int)
    func get(_ url: URL, into directory: URL) async throws -> URL
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        let timeout = TimeInterval(MoodleClient.requestTimeout.components.seconds)
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = TimeInterval(ToolCatalog.callTimeLimit.components.seconds - 10)
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.httpAdditionalHeaders = ["User-Agent": "moodle-mcp"]
        session = URLSession(configuration: configuration, delegate: SameOriginRedirects(), delegateQueue: nil)
    }

    public func post(_ url: URL, body: Data) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    public func get(_ url: URL, into directory: URL) async throws -> URL {
        try await DownloadWriter.receive(into: directory) { writer in
            let task = session.dataTask(with: url)
            let stream = DataTaskStream(writer: writer)
            task.delegate = stream
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    stream.start(task, continuation: continuation)
                }
            } onCancel: {
                task.cancel()
            }
        }
    }
}

private final class DataTaskStream: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let writer: DownloadWriter
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    private var outcome: Result<Void, any Error>?
    private var failure: (any Error)?

    init(writer: DownloadWriter) { self.writer = writer }

    func start(_ task: URLSessionDataTask, continuation: CheckedContinuation<Void, any Error>) {
        lock.lock()
        if let outcome {
            lock.unlock()
            continuation.resume(with: outcome)
            return
        }
        self.continuation = continuation
        lock.unlock()
        task.resume()
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(RedirectPolicy.allows(from: task.originalRequest?.url, to: request.url) ? request : nil)
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let http = response as? HTTPURLResponse
        do {
            try writer.begin(status: http?.statusCode ?? 0, contentType: http?.value(forHTTPHeaderField: "Content-Type"))
            completionHandler(.allow)
        } catch {
            failure = error
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard failure == nil else { return }
        do {
            try writer.append(data)
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let result: Result<Void, any Error> = (failure ?? error).map { .failure($0) } ?? .success(())
        lock.lock()
        guard let continuation else {
            outcome = result
            lock.unlock()
            return
        }
        self.continuation = nil
        lock.unlock()
        continuation.resume(with: result)
    }
}

final class DownloadWriter: @unchecked Sendable {
    private let directory: URL
    private var looksLikeJSON = false
    private var held = Data()
    private var deciding = true
    private var handle: FileHandle?
    private(set) var file: URL?

    init(directory: URL) { self.directory = directory }

    static func receive(
        into directory: URL, _ transfer: (DownloadWriter) async throws -> Void
    ) async throws -> URL {
        let writer = DownloadWriter(directory: directory)
        do {
            try await transfer(writer)
            return try writer.finish()
        } catch {
            writer.abandon()
            throw error
        }
    }

    func begin(status: Int, contentType: String?) throws(MoodleError) {
        guard status == 200 else { throw .httpStatus(status) }
        looksLikeJSON = contentType?.lowercased().hasPrefix("application/json") == true
    }

    func append(_ data: Data) throws(MoodleError) {
        guard !data.isEmpty else { return }
        if deciding {
            if held.isEmpty, data.first == UInt8(ascii: "{") { looksLikeJSON = true }
            guard looksLikeJSON else {
                deciding = false
                try write(data)
                return
            }
            held.append(data)
            guard held.count > MoodleClient.errorBodyLimit else { return }
            deciding = false
            let start = held
            held = Data()
            try write(start)
            return
        }
        try write(data)
    }

    func finish() throws(MoodleError) -> URL {
        if deciding {
            deciding = false
            if looksLikeJSON { try MoodleClient.raiseErrorBody(held) }
            try write(held)
        }
        do {
            try handle?.close()
        } catch {
            throw .configuration("The file could not be written under \(directory.path).")
        }
        handle = nil
        guard let file else { throw .configuration("The file could not be written under \(directory.path).") }
        return file
    }

    func abandon() {
        try? handle?.close()
        handle = nil
        if let file { MoodleClient.discard(file) }
        file = nil
    }

    private func write(_ data: Data) throws(MoodleError) {
        do {
            if handle == nil {
                let part = directory.appendingPathComponent(".moodle-mcp-\(UUID().uuidString).part")
                let descriptor = open(part.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
                guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                file = part
                handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            }
            try handle?.write(contentsOf: data)
        } catch let error as POSIXError where error.code == .EPERM || error.code == .EACCES {
            throw .configuration(MoodleTools.downloadsRefused)
        } catch {
            throw .configuration("The file could not be written under \(directory.path).")
        }
    }
}

final class SameOriginRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        RedirectPolicy.allows(from: task.originalRequest?.url, to: request.url) ? request : nil
    }
}

public enum RedirectPolicy {
    public static func allows(from original: URL?, to target: URL?) -> Bool {
        guard let original, let target else { return false }
        return target.scheme?.lowercased() == "https"
            && original.scheme?.lowercased() == "https"
            && target.host?.lowercased() == original.host?.lowercased()
            && (target.port ?? 443) == (original.port ?? 443)
            && target.user == nil && target.password == nil
    }
}

actor RequestGate {
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var lastStart: ContinuousClock.Instant?
    private let minimumInterval: Duration
    private let sleep: @Sendable (Duration) async -> Void

    init(minimumInterval: Duration, sleep: @escaping @Sendable (Duration) async -> Void) {
        self.minimumInterval = minimumInterval
        self.sleep = sleep
    }

    func acquire() async {
        if busy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            busy = true
        }
        if let lastStart {
            let elapsed = ContinuousClock.now - lastStart
            if elapsed < minimumInterval { await sleep(minimumInterval - elapsed) }
        }
        lastStart = .now
    }

    func release() {
        if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() }
    }
}

public final class MoodleClient: Sendable {
    public static let requestTimeout = Duration.seconds(30)
    public static let minimumInterval = Duration.milliseconds(500)
    public static let retryDelay = Duration.seconds(2)
    static let errorBodyLimit = 64 * 1024

    public let siteURL: URL
    private let tokenStore: any TokenStore
    private let transport: any HTTPTransport
    private let gate: RequestGate
    private let sleep: @Sendable (Duration) async -> Void
    private let retryDelay: Duration

    public init(
        siteURL: URL, tokenStore: any TokenStore, transport: any HTTPTransport = URLSessionTransport(),
        minimumInterval: Duration = MoodleClient.minimumInterval, retryDelay: Duration = MoodleClient.retryDelay,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.siteURL = siteURL
        self.tokenStore = tokenStore
        self.transport = transport
        self.gate = RequestGate(minimumInterval: minimumInterval, sleep: sleep)
        self.sleep = sleep
        self.retryDelay = retryDelay
    }

    var restURL: URL {
        var components = URLComponents(
            url: siteURL.appendingPathComponent("webservice/rest/server.php"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "moodlewsrestformat", value: "json")]
        return components.url!
    }

    var tokenURL: URL { siteURL.appendingPathComponent("login/token.php") }

    public func call<T: Decodable>(
        _ function: WebServiceFunction, _ parameters: [FormParameter] = []
    ) async throws(MoodleError) -> T {
        let data = try await callRaw(function, parameters)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw .unexpectedResponse("\(function.rawValue) did not decode as \(T.self).")
        }
    }

    public func callJSON(_ function: WebServiceFunction, _ parameters: [FormParameter] = []) async throws(MoodleError) -> JSON {
        try JSON.parse(try await callRaw(function, parameters))
    }

    public func downloadFile(_ fileURL: URL, into directory: URL) async throws(MoodleError) -> URL {
        guard Self.pluginfileContext(of: fileURL, site: siteURL) != nil,
            var components = URLComponents(url: fileURL, resolvingAgainstBaseURL: false)
        else {
            throw .badArgument(name: "url", reason: "only file URLs of this Moodle site (…/pluginfile.php/…) can be downloaded.")
        }
        let sitePath = Self.sitePath(siteURL)
        let plain = sitePath + "/pluginfile.php/"
        if components.percentEncodedPath.hasPrefix(plain) {
            components.percentEncodedPath = sitePath + "/webservice/pluginfile.php/"
                + components.percentEncodedPath.dropFirst(plain.count)
        }
        let token = try tokenStore.readToken()
        components.fragment = nil
        components.queryItems = [URLQueryItem(name: "token", value: token)]
        guard let authorised = components.url else { throw .badArgument(name: "url", reason: "not a URL.") }

        var attempt = 1
        while true {
            let started = ContinuousClock.now
            await gate.acquire()
            let result: Result<URL, any Error>
            do { result = .success(try await transport.get(authorised, into: directory)) } catch { result = .failure(error) }
            await gate.release()
            do throws(MoodleError) {
                let file = try Self.downloaded(result)
                Diagnostics.request("pluginfile", attempt: attempt, outcome: "ok", since: started)
                return file
            } catch {
                let redacted = error.redacting(token)
                Diagnostics.request("pluginfile", attempt: attempt, outcome: redacted.code.lowercased(), since: started)
                guard redacted.isTransient, attempt == 1, !Task.isCancelled else { throw redacted }
                attempt += 1
                await sleep(retryDelay)
            }
        }
    }

    private static func downloaded(_ result: Result<URL, any Error>) throws(MoodleError) -> URL {
        switch result {
        case .success(let file): return file
        case .failure(let error as MoodleError): throw error
        case .failure(let error as URLError) where error.code == .timedOut:
            throw .network("the transfer timed out before the file arrived; a file this large may not finish within one call")
        case .failure(let error as URLError): throw .network("URLError \(error.code.rawValue)")
        case .failure: throw .configuration("The download could not be written to this Mac.")
        }
    }

    public static func pluginfileContext(of url: URL, site: URL) -> Int? {
        guard url.scheme?.lowercased() == "https", site.scheme?.lowercased() == "https",
            let host = url.host?.lowercased(), host == site.host?.lowercased(),
            (url.port ?? 443) == (site.port ?? 443),
            url.user == nil, url.password == nil,
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        let raw = components.percentEncodedPath
        let lowered = raw.lowercased()
        guard !lowered.contains("%2f"), !lowered.contains("%5c"), !lowered.contains("%2e"), !raw.contains("\\") else {
            return nil
        }
        let segments = raw.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map(String.init)
        guard !segments.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else { return nil }
        let siteSegments = sitePath(site).split(separator: "/").map(String.init)
        guard segments.starts(with: siteSegments) else { return nil }
        var rest = Array(segments.dropFirst(siteSegments.count))
        if rest.first == "webservice" { rest.removeFirst() }
        guard rest.count >= 3, rest[0] == "pluginfile.php" else { return nil }
        return Int(rest[1])
    }

    static func sitePath(_ site: URL) -> String {
        var path = URLComponents(url: site, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? ""
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }

    static func raiseErrorBody(_ body: Data) throws(MoodleError) {
        try raiseException(in: body)
        if let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any], object["error"] != nil {
            throw .moodleException(
                errorCode: object["errorcode"] as? String ?? "unknown",
                message: Redaction.scrub(object["error"] as? String ?? ""))
        }
    }

    static func discard(_ file: URL) {
        try? FileManager.default.removeItem(at: file)
    }

    public func callRaw(_ function: WebServiceFunction, _ parameters: [FormParameter]) async throws(MoodleError) -> Data {
        guard !ForbiddenFunctions.matches(function.rawValue) else { throw .functionForbidden(function.rawValue) }
        let token = try tokenStore.readToken()
        let pairs = [("wstoken", token), ("wsfunction", function.rawValue)] + parameters.flatMap(\.pairs)
        let body = FormEncoding.encode(pairs)
        do {
            return try await send(label: function.rawValue, url: restURL, body: body)
        } catch {
            throw error.redacting(token)
        }
    }

    public func redact(_ text: String) -> String {
        Redaction.scrub(text, token: try? tokenStore.readToken())
    }

    public func requestToken(username: String, password: String) async throws(MoodleError) -> String {
        let body = FormEncoding.encode([
            ("username", username), ("password", password), ("service", "moodle_mobile_app"),
        ])
        let data = try await send(label: "login_token", url: tokenURL, body: body, cleaning: false, retrying: false)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw .unexpectedResponse("login/token.php did not answer with a JSON object.")
        }
        if let token = object["token"] as? String, !token.isEmpty { return token }
        throw .loginRefused(
            errorCode: object["errorcode"] as? String ?? "unknown",
            message: Redaction.scrub(object["error"] as? String ?? "no reason given"))
    }

    private func send(
        label: String, url: URL, body: Data, cleaning: Bool = true, retrying: Bool = true
    ) async throws(MoodleError) -> Data {
        var attempt = 1
        while true {
            let started = ContinuousClock.now
            do {
                let data = try await exchange(url: url, body: body)
                Diagnostics.request(label, attempt: attempt, outcome: "ok", since: started)
                return cleaning ? try Self.clean(data) : data
            } catch {
                Diagnostics.request(label, attempt: attempt, outcome: error.code.lowercased(), since: started)
                guard retrying, error.isTransient, attempt == 1, !Task.isCancelled else { throw error }
                attempt += 1
                await sleep(retryDelay)
            }
        }
    }

    private func exchange(url: URL, body: Data) async throws(MoodleError) -> Data {
        await gate.acquire()
        let result: Result<(Data, Int), any Error>
        do { result = .success(try await transport.post(url, body: body)) } catch { result = .failure(error) }
        await gate.release()

        let data: Data
        let status: Int
        switch result {
        case .success(let answer): (data, status) = answer
        case .failure(let error):
            if let urlError = error as? URLError { throw .network("URLError \(urlError.code.rawValue)") }
            throw .network(String(describing: type(of: error)))
        }
        guard status == 200 else { throw .httpStatus(status) }
        try Self.raiseException(in: data)
        return data
    }

    static func raiseException(in data: Data) throws(MoodleError) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            object["exception"] != nil || (object["errorcode"] != nil && object["token"] == nil)
        else { return }
        let errorCode = object["errorcode"] as? String ?? "unknown"
        if ["invalidtoken", "invalidtimedtoken", "accessexception"].contains(errorCode) { throw .tokenInvalid }
        let message = object["message"] as? String ?? object["error"] as? String ?? "no message"
        throw .moodleException(errorCode: errorCode, message: Redaction.scrub(message))
    }

    static func clean(_ data: Data) throws(MoodleError) -> Data {
        guard let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            throw .unexpectedResponse("the body is not JSON.")
        }
        guard let cleaned = try? JSONSerialization.data(withJSONObject: Redaction.dropSecrets(json), options: [.fragmentsAllowed])
        else { throw .unexpectedResponse("the body could not be re-encoded.") }
        return cleaned
    }
}
