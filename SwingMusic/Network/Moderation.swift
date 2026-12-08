import Foundation

/// Body type for endpoints whose answer does not matter ({} / {msg} / no body).
struct EmptyResponse: Decodable {}

// Moderation: complaints, ban appeals. Server: src/swingmusic/api/moderation.py.
//
//   POST /api/complaints          {target_type, target_id, reason, details?} -> 201 {complaint}
//   GET  /api/complaints/mine     -> {complaints:[...], total} (page)
//   POST /api/complaints/appeal   {username|email, reason}  (no JWT, always 202)
//   GET  /api/admin/complaints?status=open|appeal&limit&offset  (admin)
//   POST /api/admin/complaints/<id>/resolve {action, note?, ban_until?}  (admin)
//   POST /api/admin/users/<username>/ban     {reason, until?}            (admin)
//   POST /api/admin/users/<username>/unban                               (admin)
//   GET  /api/admin/users/bans                                           (admin)
//
// complaint: {"id","reporter","target_type","target_id","reason","details","status",
//             "created_at","updated_at","resolution","resolved_by"}
// status: open | appeal | resolved | rejected

struct Complaint: Decodable, Identifiable, Hashable {
    /// Empty name for an account that has since been deleted.
    static let unknownReporter = ""

    enum TargetType: String {
        case user, track, playlist, comment
        case appeal = "appeal"
        case unknown
    }

    enum Status: String {
        case open, appeal, resolved, rejected
        case unknown
    }

    let id: Int
    let reporter: String
    let targetTypeRaw: String
    let targetID: String
    let reason: String
    let details: String
    let statusRaw: String
    let createdAt: Int
    let resolution: String
    let resolvedBy: String

    var targetType: TargetType { TargetType(rawValue: targetTypeRaw) ?? .unknown }
    var status: Status { Status(rawValue: statusRaw) ?? .unknown }
    var isPending: Bool { status == .open || status == .appeal }
    var isAppeal: Bool {
        status == .appeal || targetType == .appeal || reason == Moderation.appealReason
    }

    enum CodingKeys: String, CodingKey {
        case id, reporter, reason, details, status, resolution
        case targetType = "target_type"
        case targetID = "target_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case resolvedBy = "resolved_by"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(Int.self, forKey: .id)) ?? 0
        reporter = (try? c.decodeIfPresent(String.self, forKey: .reporter)) ?? ""
        targetTypeRaw = (try? c.decode(String.self, forKey: .targetType)) ?? ""
        targetID = (try? c.decode(String.self, forKey: .targetID)) ?? ""
        reason = (try? c.decode(String.self, forKey: .reason)) ?? ""
        details = (try? c.decode(String.self, forKey: .details)) ?? ""
        statusRaw = (try? c.decode(String.self, forKey: .status)) ?? ""
        createdAt = (try? c.decode(Int.self, forKey: .createdAt)) ?? 0
        // The server sends null for an unresolved complaint and for a deleted reporter.
        resolution = (try? c.decodeIfPresent(String.self, forKey: .resolution)) ?? ""
        resolvedBy = (try? c.decodeIfPresent(String.self, forKey: .resolvedBy)) ?? ""
    }
}

/// The server marks ban appeals with this reason (moderation.py, POST /appeal).
enum Moderation {
    static let appealReason = "appeal"

    /// The server pages complaints as {"items": [...], "limit", "offset", "total"}.
    struct Page: Decodable {
        var items: [Complaint] = []
        var total: Int = 0

        enum CodingKeys: String, CodingKey { case items, total }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            items = (try? c.decode([Complaint].self, forKey: .items)) ?? []
            total = (try? c.decode(Int.self, forKey: .total)) ?? items.count
        }

        /// Kept for the views, which read `complaints`.
        var complaints: [Complaint] { items }
    }

    /// Complaint reasons the server accepts (REASONS in moderation.py).
    static let reasons = ["spam", "abuse", "copyright", "other"]

    struct SendResult: Equatable {
        var accepted: Bool
    }

    /// Sends a complaint about a user or a track.
    static func sendComplaint(
        targetType: String, targetID: String, reason: String, details: String
    ) async throws -> SendResult {
        struct B: Encodable {
            let target_type: String
            let target_id: String
            let reason: String
            let details: String
        }
        struct R: Decodable { var complaint: Complaint?; var id: Int? }
        let res: R = try await API.shared.post(
            "/api/complaints",
            body: B(target_type: targetType, target_id: targetID, reason: reason, details: details)
        )
        return SendResult(accepted: res.complaint != nil || res.id != nil)
    }

    /// My complaints, newest first (server orders by created_at DESC).
    static func myComplaints(limit: Int = 50, offset: Int = 0) async throws -> Page {
        try await API.shared.get(
            "/api/complaints/mine",
            q: ["limit": String(limit), "offset": String(offset)]
        )
    }

    /// Admin: all complaints by status filter ("open", "appeal", or anything = all).
    static func allComplaints(status: String?, limit: Int = 50, offset: Int = 0) async throws -> Page {
        var q = ["limit": String(limit), "offset": String(offset)]
        if let status, !status.isEmpty { q["status"] = status }
        return try await API.shared.get("/api/admin/complaints", q: q)
    }

    enum ResolveAction: String, CaseIterable {
        case ban, unban, reject, dismiss
    }

    /// Admin: resolve a complaint (ban/unban/reject/dismiss).
    static func resolve(
        _ id: Int, action: ResolveAction, note: String = "", banUntil: String? = nil
    ) async throws {
        struct B: Encodable {
            let action: String
            let note: String
            let ban_until: String?
        }
        let _: EmptyResponse = try await API.shared.post(
            "/api/admin/complaints/\(id)/resolve",
            body: B(action: action.rawValue, note: note, ban_until: banUntil)
        )
    }

    /// One entry of GET /api/admin/users/bans: the ban record plus the account.
    struct BanEntry: Decodable, Identifiable, Hashable {
        let username: String
        let reason: String
        /// Unix seconds; nil = permanent.
        let until: Int?
        let by: String

        var id: String { username }
        var isPermanent: Bool { until == nil }

        enum CodingKeys: String, CodingKey {
            case id, username, reason, by, until, untilTs = "until_ts"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // The server keys the entry by account ({"user": {...}}) and gives both an
            // ISO string and a unix number for the end of the ban.
            username = (try? c.decodeIfPresent(String.self, forKey: .username)) ?? ""
            reason = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? ""
            by = (try? c.decodeIfPresent(String.self, forKey: .by)) ?? ""
            if let ts = try? c.decodeIfPresent(Int.self, forKey: .untilTs) {
                until = ts
            } else {
                // Older payloads only had the ISO string.
                let text = (try? c.decodeIfPresent(String.self, forKey: .until)) ?? ""
                until = Self.parseISO(text)
            }
        }

        private static func parseISO(_ text: String) -> Int? {
            guard !text.isEmpty else { return nil }
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = f.date(from: text) { return Int(d.timeIntervalSince1970) }
            f.formatOptions = [.withInternetDateTime]
            return f.date(from: text).map { Int($0.timeIntervalSince1970) }
        }
    }

    /// Admin: list of active bans.
    static func bans() async throws -> [BanEntry] {
        struct R: Decodable { var bans: [BanEntry] = [] }
        let res: R = try await API.shared.get("/api/admin/users/bans")
        return res.bans
    }

    /// Admin: ban a user. `until` = ISO 8601 date/datetime string; nil = permanent.
    static func ban(username: String, reason: String, until: String?) async throws {
        struct B: Encodable {
            let reason: String
            let until: String?
        }
        let _: EmptyResponse = try await API.shared.post(
            "/api/admin/users/\(username)/ban",
            body: B(reason: reason, until: until)
        )
    }

    /// Admin: lift a ban.
    static func unban(username: String) async throws {
        struct B: Encodable {}
        let _: EmptyResponse = try await API.shared.post(
            "/api/admin/users/\(username)/unban", body: B()
        )
    }
}

/// The public (no-JWT) appeal endpoint. The server always answers 202 so the
/// answer never reveals whether the account exists.
enum BanAppeal {
    struct Input: Equatable {
        var login: String      // user name or e-mail typed on the login screen
        var reason: String
    }

    /// Body the server expects: either {"username": ...} or {"email": ...}.
    static func body(for input: Input) -> [String: String] {
        let login = input.login.trimmingCharacters(in: .whitespacesAndNewlines)
        if AccountAuth.isValidEmail(login) {
            return ["email": login.lowercased(), "reason": input.reason.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        return ["username": login, "reason": input.reason.trimmingCharacters(in: .whitespacesAndNewlines)]
    }

    /// Validation: needs a login and a reason (2..2000 chars). Returns the first problem.
    static func validate(_ input: Input) -> String? {
        if input.login.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(localized: "moderation.appealNeedLogin", defaultValue: "Enter your user name or e-mail.")
        }
        let reason = input.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if reason.count < 2 {
            return String(localized: "moderation.appealNeedReason", defaultValue: "Tell us why the ban should be lifted.")
        }
        if reason.count > 2000 {
            return String(localized: "moderation.appealTooLong", defaultValue: "The text is too long.")
        }
        return nil
    }

    /// Sends the appeal. The server answers 202 with {"msg": ...} whatever happens;
    /// a network failure is still an error the user must see.
    static func send(_ input: Input) async throws -> Bool {
        let payload = body(for: input)
        struct B: Encodable { var username: String?; var email: String?; var reason: String }
        let body = B(
            username: payload["username"],
            email: payload["email"],
            reason: payload["reason"] ?? ""
        )
        let _: EmptyResponse = try await API.shared.post(
            "/api/complaints/appeal", body: body, authenticated: false
        )
        return true
    }
}
