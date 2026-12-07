import Foundation

// Download by link (server: src/swingmusic/api/drop.py, library/drop/queue.py). Paste a SoundCloud or
// Yandex Music link to a track, album or playlist; the server downloads it, tags it, adds the cover
// and .lrc, and skips what is already in the library.
//
//   POST /api/drop          {"url": "..."}  -> 202 {"job_id", "id", "state"}; 400 {"error"}
//   GET  /api/drop                          -> {"jobs": [job without "tracks"]}
//   GET  /api/drop/<job_id>                 -> job with "tracks"; 404 {"error"}
//
// job:   {"id","url","state","total","done","error","created_at","started_at","finished_at",
//         "counters": {"done","skip","error","wait"}, "tracks": [track]}
// state: queued | resolving | downloading | finished | error
// track: {"n","artist","title","status","reason","detail": [String]}, status: wait | done | skip | error

struct DropTrack: Decodable, Identifiable, Hashable {
    enum Status: String {
        case wait, done, skip, error
    }

    let n: Int
    let title: String
    let artist: String
    let statusRaw: String
    let reason: String
    let detail: [String]

    var id: Int { n }
    var status: Status { Status(rawValue: statusRaw) ?? .wait }
    var isSkipped: Bool { status == .skip }

    enum CodingKeys: String, CodingKey { case n, title, artist, status, reason, detail }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        n = (try? c.decode(Int.self, forKey: .n)) ?? 0
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        artist = (try? c.decode(String.self, forKey: .artist)) ?? ""
        statusRaw = (try? c.decode(String.self, forKey: .status)) ?? DropTrack.Status.wait.rawValue
        reason = (try? c.decode(String.self, forKey: .reason)) ?? ""
        detail = (try? c.decode([String].self, forKey: .detail)) ?? []
    }
}

struct DropJob: Decodable, Identifiable, Hashable {
    enum State: String {
        case queued, resolving, downloading, finished, error
    }

    struct Counters: Decodable, Hashable {
        var done = 0
        var skip = 0
        var error = 0
        var wait = 0

        enum CodingKeys: String, CodingKey { case done, skip, error, wait }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            done = (try? c.decode(Int.self, forKey: .done)) ?? 0
            skip = (try? c.decode(Int.self, forKey: .skip)) ?? 0
            error = (try? c.decode(Int.self, forKey: .error)) ?? 0
            wait = (try? c.decode(Int.self, forKey: .wait)) ?? 0
        }
    }

    let id: String
    let url: String
    let stateRaw: String
    /// Tracks found behind the link (0 until it is resolved).
    let total: Int
    /// Tracks handled so far, whatever the outcome.
    let done: Int
    let error: String?
    let createdAt: Int
    let finishedAt: Int
    let counters: Counters
    /// Only GET /api/drop/<id> sends the track list.
    let tracks: [DropTrack]?

    enum CodingKeys: String, CodingKey {
        case id, job_id, url, state, total, done, error, counters, tracks
        case createdAt = "created_at"
        case finishedAt = "finished_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = (try? c.decode(String.self, forKey: .id)) ?? (try? c.decode(String.self, forKey: .job_id)) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "no id or job_id"))
        }
        self.id = id
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        stateRaw = (try? c.decode(String.self, forKey: .state)) ?? State.queued.rawValue
        total = (try? c.decode(Int.self, forKey: .total)) ?? 0
        done = (try? c.decode(Int.self, forKey: .done)) ?? 0
        let err = try? c.decode(String.self, forKey: .error)
        error = err?.isEmpty == false ? err : nil
        createdAt = (try? c.decode(Int.self, forKey: .createdAt)) ?? 0
        finishedAt = (try? c.decode(Int.self, forKey: .finishedAt)) ?? 0
        tracks = try? c.decode([DropTrack].self, forKey: .tracks)
        if let counted = try? c.decode(Counters.self, forKey: .counters) {
            counters = counted
        } else {
            var counted = Counters()
            for t in tracks ?? [] {
                switch t.status {
                case .done: counted.done += 1
                case .skip: counted.skip += 1
                case .error: counted.error += 1
                case .wait: counted.wait += 1
                }
            }
            counters = counted
        }
    }

    /// Unknown future states count as in progress rather than finished.
    var state: State? { State(rawValue: stateRaw) }
    var isBusy: Bool { state != .finished && state != .error }
    var isFailed: Bool { state == .error }

    /// 0…1 once the track count is known; nil while the link is still being resolved.
    var progress: Double? {
        guard total > 0 else { return state == .finished ? 1 : nil }
        return min(1, Double(done) / Double(total))
    }

    var doneCount: Int { counters.done }
    var skippedCount: Int { counters.skip }
    var failedCount: Int { counters.error }

    var host: String {
        guard let h = URL(string: url)?.host else { return url }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
}

extension API {
    /// Queues a link. Returns the new job id.
    func startDrop(url: String) async throws -> String {
        struct B: Encodable { let url: String }
        struct R: Decodable { let job_id: String?; let id: String? }
        let r: R = try await post("/api/drop", body: B(url: url))
        guard let id = r.job_id ?? r.id else { throw APIError.decode(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "no job id"))) }
        return id
    }

    func dropJobs() async throws -> [DropJob] {
        try Self.decodeDropJobs(try await getData("/api/drop"))
    }

    static func decodeDropJobs(_ data: Data) throws -> [DropJob] {
        struct Wrapped: Decodable { let jobs: [DropJob] }
        do {
            if let wrapped = try? JSONDecoder().decode(Wrapped.self, from: data) { return wrapped.jobs }
            return try JSONDecoder().decode([DropJob].self, from: data)
        } catch {
            throw APIError.decode(error)
        }
    }

    func dropJob(_ id: String) async throws -> DropJob {
        try await get("/api/drop/\(id)")
    }

    static func isDropLink(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: t), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, host.contains(".") else { return false }
        return true
    }
}
