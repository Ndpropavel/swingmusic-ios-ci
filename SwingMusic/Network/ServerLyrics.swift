import Foundation

// /api/lyrics/<id> на нашем сервере (форк Swing Music).
//
// Отдаёт одна из трёх форм:
//   {"status":"ok","format":"lrc","synced":true,"lines":[{"text":"...","time":1234}],"source":"yandex"}
//   {"status":"ok","format":"plain","lines":["строка", ...]}
//   {"status":"not_found","lines":[]}
//
// Строки в `lines` могут быть объектами (с временем) или просто строками —
// декодер понимает обе формы.

struct ServerLyricsLine: Decodable {
    let time: Double?
    let text: String

    init(from decoder: Decoder) throws {
        if let s = try? decoder.singleValueContainer().decode(String.self) {
            self.text = s
            self.time = nil
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.text = (try? c.decode(String.self, forKey: .text)) ?? ""
        if let d = try? c.decode(Double.self, forKey: .time) {
            self.time = d
        } else if let i = try? c.decode(Int.self, forKey: .time) {
            self.time = Double(i)
        } else {
            self.time = nil
        }
    }

    enum CodingKeys: String, CodingKey { case time, text }
}

struct ServerLyricsResponse: Decodable {
    let status: String
    let format: String?
    let synced: Bool?
    let source: String?
    let copyright: String?
    let lines: [ServerLyricsLine]

    enum CodingKeys: String, CodingKey { case status, format, synced, source, copyright, lines }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decode(String.self, forKey: .status)) ?? "not_found"
        format = try? c.decode(String.self, forKey: .format)
        synced = try? c.decode(Bool.self, forKey: .synced)
        source = try? c.decode(String.self, forKey: .source)
        copyright = try? c.decode(String.self, forKey: .copyright)
        lines = (try? c.decode([ServerLyricsLine].self, forKey: .lines)) ?? []
    }

    var isFound: Bool { status == "ok" && !lines.isEmpty }

    /// Synced when the server says so (or sent LRC) and the lines actually carry times.
    var isSynced: Bool {
        (synced ?? (format == "lrc")) && lines.contains { $0.time != nil }
    }

    /// Lines for the player. Server times are milliseconds. Unsynced lyrics are spread evenly over
    /// the track, as parseLyrics does for plain text. Blank lines are dropped, as in parseLRC.
    func parsed(trackDuration: Int? = nil) -> ParsedLyrics? {
        guard isFound else { return nil }
        let synced = isSynced
        let rows: [(time: Double?, text: String)] = lines.compactMap { line in
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return (line.time, text)
        }
        guard !rows.isEmpty else { return nil }
        let out: [LyricLine]
        if synced {
            out = rows.map { LyricLine(time: max(0, ($0.time ?? 0) / 1000.0), text: $0.text) }
                .sorted { $0.time < $1.time }
        } else {
            let total = Double(trackDuration ?? rows.count * 5)
            let step = total / Double(rows.count)
            out = rows.enumerated().map { LyricLine(time: Double($0.offset) * step, text: $0.element.text) }
        }
        let credit = copyright?.isEmpty == false ? copyright : nil
        return ParsedLyrics(lines: out, synced: synced, copyright: credit)
    }
}

extension API {
    /// GET /api/lyrics/<trackhash>: the server resolves .lrc next to the file, tags, duplicates and
    /// its own online provider, and caches the result. A track without lyrics is a 200 `not_found`.
    func serverLyrics(id: String) async throws -> ServerLyricsResponse {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return try await get("/api/lyrics/\(encoded)")
    }
}

/// Lyrics come from the user's server. Third-party lyrics services (Musixmatch, LDDC, an extra
/// lyrics server) are only contacted when this is switched on in Settings.
enum LyricsSettings {
    static let onlineProvidersKey = "onlineLyricsProviders"

    static var onlineProvidersEnabled: Bool {
        UserDefaults.standard.bool(forKey: onlineProvidersKey)
    }
}
