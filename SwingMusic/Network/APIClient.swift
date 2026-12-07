import Foundation

// MARK: - Errors

enum APIError: Error, LocalizedError {
    /// The configured server address can't be turned into a URL.
    case invalidURL
    /// The session is gone (401 after a failed token refresh). The app returns to the login screen.
    case unauthorized
    /// Login refused: wrong user name or password, or an expired pairing code.
    case invalidCredentials(String?)
    /// The account is banned on this server (login answered 403 "banned").
    case banned(String?)
    /// HTTP status >= 400 with the server's own `msg`/`error` text when it sent one.
    case server(Int, message: String? = nil)
    case decode(Error)
    case network(Error)
    /// The address answers over HTTP, but not like a Swing Music server.
    case notSwingServer

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return String(localized: "error.invalidURL", defaultValue: "The server address is not valid.")
        case .unauthorized:
            return String(localized: "error.unauthorized", defaultValue: "Your session has expired. Please sign in again.")
        case .invalidCredentials(let message):
            return message ?? String(localized: "error.invalidCredentials", defaultValue: "Wrong user name or password.")
        case .banned(let message):
            return message ?? String(localized: "account.banned", defaultValue: "This account is banned on this server.")
        case .server(let code, let message):
            if let message, !message.isEmpty { return message }
            return Self.describe(status: code)
        case .decode:
            return String(localized: "error.decode", defaultValue: "The server sent a response the app could not read.")
        case .network(let error):
            return Self.describe(network: error)
        case .notSwingServer:
            return String(localized: "error.notSwingServer", defaultValue: "This address answers, but it is not a Swing Music server.")
        }
    }

    var isUnauthorized: Bool {
        if case .unauthorized = self { return true }
        return false
    }

    static func describe(status: Int) -> String {
        switch status {
        case 401, 403:
            return String(localized: "error.forbidden", defaultValue: "Access denied by the server.")
        case 404:
            return String(localized: "error.notFound", defaultValue: "Not found on the server.")
        case 409:
            return String(localized: "error.conflict", defaultValue: "It already exists.")
        case 500...599:
            return String(localized: "error.serverFailure", defaultValue: "The server failed to handle the request (\(status)).")
        default:
            return String(localized: "error.http", defaultValue: "Request failed (\(status)).")
        }
    }

    static func describe(network error: Error) -> String {
        guard let url = error as? URLError else { return error.localizedDescription }
        switch url.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return String(localized: "error.offline", defaultValue: "No network connection.")
        case .timedOut:
            return String(localized: "error.timeout", defaultValue: "The server did not respond in time.")
        case .cannotFindHost, .dnsLookupFailed:
            return String(localized: "error.unknownHost", defaultValue: "Server not found. Check the address.")
        case .cannotConnectToHost:
            return String(localized: "error.cannotConnect", defaultValue: "Cannot connect to the server. Is it running, and is the port right?")
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected:
            return String(localized: "error.tls", defaultValue: "Secure connection failed: the server's certificate is not trusted.")
        case .appTransportSecurityRequiresSecureConnection:
            return String(localized: "error.ats", defaultValue: "This connection is blocked by iOS. Use https://.")
        case .cancelled:
            return String(localized: "error.cancelled", defaultValue: "Request cancelled.")
        default:
            return url.localizedDescription
        }
    }

    /// The `msg` / `error` text Swing Music puts in its error bodies.
    static func serverMessage(from data: Data) -> String? {
        struct Body: Decodable { let msg: String?; let error: String? }
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else { return nil }
        let text = (body.msg ?? body.error)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    /// flask-jwt-extended answers 422 (not 401) for a malformed or foreign token, with a `{"msg": …}`
    /// body. Request validation errors (flask-openapi3) are 422 too, but come as a JSON array.
    static func isAuthFailure(status: Int, body: Data) -> Bool {
        if status == 401 { return true }
        guard status == 422,
              let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let msg = obj["msg"] as? String else { return false }
        let m = msg.lowercased()
        return m.contains("token") || m.contains("signature") || m.contains("jwt") || m.contains("header")
    }
}

// MARK: - Server probe

/// `GET /onboarding-data`: the only JSON route Swing Music serves without a token, so it doubles as
/// the reachability check (the server has no `/api/ping`).
struct ServerProbe: Decodable, Equatable {
    let onboardingComplete: Bool?
    let adminExists: Bool?
    let rootDirsSet: Bool?
    let scanMessage: String?
}

// MARK: - Client

extension Notification.Name {
    /// Posted on the main queue when the server rejected the session for good.
    static let apiDidLoseAuthorization = Notification.Name("API.didLoseAuthorization")
}

final class API: @unchecked Sendable {
    static let shared = API()
    private let session: URLSession
    private let lock = NSLock()

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 40
        cfg.waitsForConnectivity = false
        session = Net.makeSession(cfg)
    }

    static let serverKey = "server"
    static let defaultServer = "http://localhost:1970"

    var base: String {
        get { UserDefaults.standard.string(forKey: Self.serverKey) ?? Self.defaultServer }
        set { UserDefaults.standard.set(newValue, forKey: Self.serverKey) }
    }

    var isServerConfigured: Bool { UserDefaults.standard.string(forKey: Self.serverKey) != nil }

    // MARK: Tokens (Keychain)

    var token: String? {
        get {
            lock.lock(); defer { lock.unlock() }
            if let t = cachedToken { return t }
            if UserDefaults.standard.string(forKey: Self.serverKey) == nil {
                Keychain.set(nil, for: "token")
                return nil
            }
            if let legacy = UserDefaults.standard.string(forKey: "token") {
                Keychain.set(legacy, for: "token")
                UserDefaults.standard.removeObject(forKey: "token")
            }
            cachedToken = Keychain.get("token")
            return cachedToken
        }
        set {
            lock.lock(); defer { lock.unlock() }
            cachedToken = newValue
            Keychain.set(newValue, for: "token")
            UserDefaults.standard.removeObject(forKey: "token")
        }
    }
    private var cachedToken: String?

    /// Lets the client renew the 30-day access token without asking for the password again.
    var refreshToken: String? {
        get { Keychain.get("refreshToken") }
        set { Keychain.set(newValue, for: "refreshToken") }
    }

    var authed: Bool { token != nil }

    // MARK: Media URLs

    func img(_ path: String, size: String = "medium") -> URL? {
        mediaImageURL(kind: "thumbnail", path: path, size: size)
    }

    // The server has /img/artist/<file> (large), /small/ and /medium/.
    func artistImg(_ path: String, size: String = "medium") -> URL? {
        let s = ["small", "medium"].contains(size) ? size : ""
        return mediaImageURL(kind: "artist", path: path, size: s)
    }

    // The server has /img/mix/small/ and /medium/ only.
    func mixImg(_ path: String, size: String = "medium") -> URL? {
        mediaImageURL(kind: "mix", path: path, size: size == "small" ? "small" : "medium")
    }

    // Custom playlist covers are served at one size only.
    func playlistImg(_ path: String) -> URL? {
        mediaImageURL(kind: "playlist", path: path, size: "")
    }

    func stream(_ hash: String, filepath: String) -> URL? {
        streamURLs(hash, filepath: filepath).first
    }

    private static let queryValueAllowed: CharacterSet = {
        var s = CharacterSet.alphanumerics
        s.insert(charactersIn: "-_.!~*'()")
        return s
    }()

    static func encodeQueryValue(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: queryValueAllowed) ?? value
    }

    /// Audio URLs for a track, best first.
    ///
    /// `GET /file/<trackhash>?filepath=…&quality=…` supports Range requests (needed for seeking) and, with
    /// a premium license, MP3 transcoding; `filepath` is a required query parameter. `/legacy` is the
    /// last resort: it sends the whole file as an attachment, without Range support.
    func streamURLs(_ hash: String, filepath: String, quality: String = "original") -> [URL] {
        let fp = Self.encodeQueryValue(filepath)
        let q = Self.encodeQueryValue(quality)
        var paths = ["/file/\(hash)?filepath=\(fp)&quality=\(q)"]
        if quality != "original" {
            paths.append("/file/\(hash)?filepath=\(fp)&quality=original")
        }
        paths.append("/file/\(hash)/legacy?filepath=\(fp)")
        return paths.compactMap { URL(string: base + $0) }
    }

    // MARK: Requests

    func makeURL(_ path: String, query: [String: String] = [:]) throws -> URL {
        guard var c = URLComponents(string: base + path) else { throw APIError.invalidURL }
        if !query.isEmpty {
            c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = c.url, url.scheme != nil, url.host != nil else { throw APIError.invalidURL }
        return url
    }

    func get<T: Decodable>(_ path: String, q: [String: String] = [:]) async throws -> T {
        try decode(try await getData(path, q: q), path: path)
    }

    func getData(_ path: String, q: [String: String] = [:]) async throws -> Data {
        let r = URLRequest(url: try makeURL(path, query: q))
        return try await send(r).data
    }

    func post<T: Decodable, B: Encodable>(_ path: String, body: B, authenticated: Bool = true) async throws -> T {
        try decode(try await postData(path, body: body, authenticated: authenticated), path: path)
    }

    func postData<B: Encodable>(_ path: String, body: B, authenticated: Bool = true) async throws -> Data {
        var r = URLRequest(url: try makeURL(path))
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(body)
        return try await send(r, authenticated: authenticated).data
    }

    private func decode<T: Decodable>(_ data: Data, path: String) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch {
            Log.error("net", "\(path) — decode \(T.self) failed: \(error)")
            throw APIError.decode(error)
        }
    }

    /// Sends a request with the bearer token. On 401 it refreshes the token once and retries; if that
    /// fails the session is dropped and `.apiDidLoseAuthorization` is posted.
    @discardableResult
    func send(_ request: URLRequest, authenticated: Bool = true, retryAfterRefresh: Bool = true) async throws -> (data: Data, response: HTTPURLResponse) {
        var r = request
        let sentToken = authenticated ? token : nil
        if let sentToken { r.setValue("Bearer \(sentToken)", forHTTPHeaderField: "Authorization") }

        let method = r.httpMethod ?? "GET"
        let path = r.url.map { $0.path } ?? "?"
        let start = Date()

        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await session.data(for: r) }
        catch {
            Log.error("net", "\(method) \(path) — network failure: \(error.localizedDescription)")
            throw APIError.network(error)
        }
        guard let http = resp as? HTTPURLResponse else { throw APIError.network(URLError(.badServerResponse)) }

        let ms = Int(Date().timeIntervalSince(start) * 1000)
        if http.statusCode >= 400 {
            Log.error("net", "\(method) \(path) → \(http.statusCode) (\(ms)ms, \(data.count)B)")
        } else {
            Log.debug("net", "\(method) \(path) → \(http.statusCode) (\(ms)ms, \(data.count)B)")
        }

        if authenticated, APIError.isAuthFailure(status: http.statusCode, body: data) {
            // Only a request that carried a token can prove the token bad.
            guard sentToken != nil else { throw APIError.unauthorized }
            if retryAfterRefresh, await refreshAccessToken(rejected: sentToken) {
                return try await send(request, authenticated: true, retryAfterRefresh: false)
            }
            invalidateSession()
            throw APIError.unauthorized
        }
        if http.statusCode >= 400 {
            throw APIError.server(http.statusCode, message: APIError.serverMessage(from: data))
        }
        return (data, http)
    }

    // MARK: Token refresh

    private var refreshTask: Task<Bool, Never>?

    /// `POST /auth/refresh` with the refresh token as bearer. Concurrent 401s share one refresh.
    private func refreshAccessToken(rejected: String?) async -> Bool {
        let task: Task<Bool, Never> = lock.withLock {
            // Another request already got a fresh token while this one was in flight.
            if let current = cachedToken, current != rejected { return Task { true } }
            if let running = refreshTask { return running }
            let t = Task { [weak self] () -> Bool in
                guard let self else { return false }
                return await self.performRefresh()
            }
            refreshTask = t
            return t
        }
        let ok = await task.value
        lock.withLock { refreshTask = nil }
        return ok
    }

    private func performRefresh() async -> Bool {
        guard let refresh = refreshToken, let url = try? makeURL("/auth/refresh") else { return false }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.setValue("Bearer \(refresh)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await session.data(for: r),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let res = try? JSONDecoder().decode(AuthResponse.self, from: data),
              let access = res.accesstoken else {
            Log.info("auth", "Token refresh failed")
            return false
        }
        token = access
        if let newRefresh = res.refreshtoken { refreshToken = newRefresh }
        Log.info("auth", "Access token refreshed")
        return true
    }

    func invalidateSession() {
        let hadToken = token != nil
        token = nil
        refreshToken = nil
        guard hadToken else { return }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .apiDidLoseAuthorization, object: nil)
        }
    }

    // MARK: Server address & login

    /// Finds the address form (http/https) that answers like a Swing Music server.
    func probeServer(_ raw: String) async throws -> (base: String, info: ServerProbe) {
        let candidates = serverCandidates(raw)
        guard !candidates.isEmpty else { throw APIError.invalidURL }
        var lastError: Error = APIError.invalidURL
        for candidate in candidates {
            do {
                return (candidate, try await probe(candidate))
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func probe(_ candidate: String) async throws -> ServerProbe {
        guard let url = URL(string: candidate + "/onboarding-data"), url.host != nil else { throw APIError.invalidURL }
        var r = URLRequest(url: url)
        r.timeoutInterval = 6
        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await session.data(for: r) }
        catch { throw APIError.network(error) }
        guard let http = resp as? HTTPURLResponse else { throw APIError.notSwingServer }
        guard http.statusCode == 200 else {
            if http.statusCode == 404 { throw APIError.notSwingServer }
            throw APIError.server(http.statusCode, message: APIError.serverMessage(from: data))
        }
        guard let info = try? JSONDecoder().decode(ServerProbe.self, from: data),
              info.onboardingComplete != nil || info.adminExists != nil else {
            throw APIError.notSwingServer
        }
        return info
    }

    func isReachable() async -> Bool {
        (try? await probe(base)) != nil
    }

    func login(server: String, user: String, pass: String) async throws {
        struct B: Encodable { let username, password: String }
        let (found, _) = try await probeServer(server)
        base = found
        do {
            let data = try await postData("/auth/login", body: B(username: user, password: pass), authenticated: false)
            try store(try decode(data, path: "/auth/login"))
        } catch APIError.server(let code, _) where code == 401 || code == 404 {
            // /auth/login answers 404 "User not found" and 401 for a wrong password.
            throw APIError.invalidCredentials(code == 404
                ? String(localized: "error.userNotFound", defaultValue: "No such user on this server.")
                : String(localized: "error.wrongPassword", defaultValue: "Wrong password."))
        }
    }

    /// `POST /api/auth/login`: e-mail (the server also accepts a user name there) + password.
    func loginWithEmail(server: String, email: String, pass: String) async throws {
        struct B: Encodable { let email, password: String }
        try await accountRequest(server: server, path: "/api/auth/login", body: B(email: email, password: pass))
    }

    /// `POST /api/auth/register`: creates the account; the server answers with tokens, so it also signs in.
    func register(server: String, email: String, username: String, pass: String) async throws {
        struct B: Encodable { let email, password, username: String }
        try await accountRequest(server: server, path: "/api/auth/register",
                                 body: B(email: email, password: pass, username: username))
    }

    /// The account endpoints answer errors with an `error` code; the raw body is needed to map it,
    /// so this does not go through `send` (which only keeps the `msg`).
    private func accountRequest<B: Encodable>(server: String, path: String, body: B) async throws {
        let (found, _) = try await probeServer(server)
        base = found
        var r = URLRequest(url: try makeURL(path))
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await session.data(for: r) }
        catch { throw APIError.network(error) }
        guard let http = resp as? HTTPURLResponse else { throw APIError.network(URLError(.badServerResponse)) }
        guard (200..<300).contains(http.statusCode) else {
            Log.error("net", "POST \(path) → \(http.statusCode)")
            let problem = AccountAuth.problem(status: http.statusCode, data: data)
            if case .banned = problem { throw APIError.banned(problem.message) }
            throw APIError.invalidCredentials(problem.message)
        }
        try store(try decode(data, path: path))
    }

    func loginWithPairingCode(server: String, code: String) async throws {
        let (found, _) = try await probeServer(server)
        base = found
        do {
            let data = try await getData("/auth/pair", q: ["code": code])
            try store(try decode(data, path: "/auth/pair"))
        } catch APIError.server(400, _) {
            throw APIError.invalidCredentials(String(localized: "error.pairCode", defaultValue: "This pairing code is invalid or already used."))
        }
    }

    private func store(_ res: AuthResponse) throws {
        guard let t = res.accesstoken, !t.isEmpty else { throw APIError.invalidCredentials(res.msg) }
        token = t
        refreshToken = res.refreshtoken
    }

    func logout() {
        token = nil
        refreshToken = nil
    }

    func normalizedServer(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var withScheme = trimmed
        if !(trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")) {
            withScheme = Self.defaultScheme(for: trimmed) + "://" + Self.bracketIPv6(trimmed)
        }
        while withScheme.hasSuffix("/") { withScheme.removeLast() }
        return withScheme
    }

    static func defaultScheme(for input: String) -> String {
        let hostPort = input.split(separator: "/").first.map(String.init) ?? input
        if hostPort.hasPrefix("[") || hostPort.filter({ $0 == ":" }).count > 1 { return "http" }
        let parts = hostPort.split(separator: ":", maxSplits: 1).map(String.init)
        let host = parts.first ?? hostPort
        let port = parts.count > 1 ? Int(parts[1]) : nil
        if let port { return port == 443 ? "https" : "http" }
        let isIPv4 = host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil
        if host == "localhost" || host.hasSuffix(".local") || isIPv4 || !host.contains(".") { return "http" }
        return "https"
    }

    private static func bracketIPv6(_ input: String) -> String {
        let hostPort = input.split(separator: "/").first.map(String.init) ?? input
        guard !hostPort.hasPrefix("["), hostPort.filter({ $0 == ":" }).count > 1 else { return input }
        return "[" + input + "]"
    }

    func serverCandidates(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let first = normalizedServer(raw)
        guard !(trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")) else { return [first] }
        let other = first.hasPrefix("https://")
            ? "http://" + first.dropFirst("https://".count)
            : "https://" + first.dropFirst("http://".count)
        return [first, String(other)]
    }

    private func mediaImageURL(kind: String, path: String, size: String) -> URL? {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty else { return nil }

        let parts = trimmedPath.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let rawFile = String(parts[0]).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !rawFile.isEmpty else { return nil }

        let encodedFile = rawFile.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rawFile
        let sizeSegment = size.isEmpty ? "" : "\(size)/"

        var urlString = "\(base)/img/\(kind)/\(sizeSegment)\(encodedFile)"
        if parts.count == 2 {
            urlString += "?\(parts[1])"
        }

        return URL(string: urlString)
    }
}

final class Net: NSObject, URLSessionDelegate {
    static let shared = Net()

    static let allowInsecureTLSKey = "allowInsecureTLS"
    static var allowInsecureTLS: Bool {
        get { UserDefaults.standard.bool(forKey: allowInsecureTLSKey) }
        set { UserDefaults.standard.set(newValue, forKey: allowInsecureTLSKey) }
    }

    static var session: URLSession { shared.sharedSession }

    private lazy var sharedSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    static func makeSession(_ cfg: URLSessionConfiguration) -> URLSession {
        URLSession(configuration: cfg, delegate: shared, delegateQueue: nil)
    }

    private static func isConfiguredServer(_ host: String) -> Bool {
        guard let serverHost = URL(string: API.shared.base)?.host, !serverHost.isEmpty else { return false }
        return serverHost.caseInsensitiveCompare(host) == .orderedSame
    }

    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard Net.allowInsecureTLS, Net.isConfiguredServer(challenge.protectionSpace.host) else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

// MARK: - E-mail accounts

/// Rules and error mapping for the server's e-mail accounts (`/api/auth/register`, `/api/auth/login`).
/// The checks mirror the server so most mistakes are shown before a request; the server decides.
enum AccountAuth {
    static let minPasswordLength = 8
    static let maxPasswordLength = 256

    enum Problem: Equatable {
        case invalidEmail
        case weakPassword
        case passwordMismatch
        case reservedUsername
        case emailTaken
        case usernameTaken
        case registrationClosed
        case invalidCredentials
        case throttled
        /// The account is banned; `message` is the server's reason (and, if set, the end date).
        case banned(String?)
        /// The server predates e-mail accounts.
        case unsupported
        case other(String?)

        var message: String {
            switch self {
            case .invalidEmail:
                return String(localized: "account.invalidEmail", defaultValue: "This doesn't look like an e-mail address.")
            case .weakPassword:
                return String(localized: "account.weakPassword", defaultValue: "The password must be 8 to 256 characters long.")
            case .passwordMismatch:
                return String(localized: "account.passwordMismatch", defaultValue: "The passwords don't match.")
            case .reservedUsername:
                return String(localized: "account.reservedUsername", defaultValue: "This user name is reserved.")
            case .emailTaken:
                return String(localized: "account.emailTaken", defaultValue: "This e-mail is already registered.")
            case .usernameTaken:
                return String(localized: "account.usernameTaken", defaultValue: "This user name is taken.")
            case .registrationClosed:
                return String(localized: "account.registrationClosed", defaultValue: "Registration is closed on this server.")
            case .invalidCredentials:
                return String(localized: "account.invalidCredentials", defaultValue: "Wrong e-mail or password.")
            case .throttled:
                return String(localized: "account.throttled", defaultValue: "Too many attempts. Try again in a few minutes.")
            case .banned(let reason):
                if let reason, !reason.isEmpty { return reason }
                return String(localized: "account.banned", defaultValue: "This account is banned on this server.")
            case .unsupported:
                return String(localized: "account.unsupported", defaultValue: "This server doesn't support e-mail accounts yet. Sign in with your user name.")
            case .other(let message):
                if let message, !message.isEmpty { return message }
                return String(localized: "account.failed", defaultValue: "The server refused the request.")
            }
        }
    }

    static func isValidEmail(_ raw: String) -> Bool {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, email.count <= 254 else { return false }
        return email.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil
    }

    /// The first problem of a registration form, nil when it can be sent.
    static func validateRegistration(email: String, password: String, confirm: String, username: String) -> Problem? {
        if !isValidEmail(email) { return .invalidEmail }
        if password.count < minPasswordLength || password.count > maxPasswordLength { return .weakPassword }
        if password != confirm { return .passwordMismatch }
        if username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "guest" { return .reservedUsername }
        return nil
    }

    /// Maps a failed answer of `/api/auth/*`. The server always sends an `error` code; an answer
    /// without one comes from a server that doesn't have these routes (404/405, or 401 from its
    /// JWT guard).
    static func problem(status: Int, data: Data) -> Problem {
        struct Body: Decodable { let msg: String?; let error: String? }
        let body = try? JSONDecoder().decode(Body.self, from: data)
        if let code = body?.error {
            switch code {
            case "invalid_email": return .invalidEmail
            case "weak_password": return .weakPassword
            case "username_reserved": return .reservedUsername
            case "email_taken": return .emailTaken
            case "username_taken": return .usernameTaken
            case "registration_closed": return .registrationClosed
            case "invalid_credentials": return .invalidCredentials
            case "throttled": return .throttled
            case "banned": return .banned(body?.msg)
            default: return .other(body?.msg)
            }
        }
        switch status {
        case 401, 404, 405: return .unsupported
        case 429: return .throttled
        default: return .other(body?.msg)
        }
    }
}
