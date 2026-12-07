import Foundation

// MARK: - Library scan (POST /api/scan, GET /api/scan/status)

struct ScanStart: Decodable, Equatable {
    /// "started", or "running" when a scan was already in progress (HTTP 409).
    let status: String
    let force: Bool?

    var alreadyRunning: Bool { status == "running" }
}

struct ScanStatus: Decodable, Equatable {
    struct Counters: Decodable, Equatable {
        let added: Int
        let updated: Int
        let removed: Int
        let unchanged: Int
        let failed: Int
        let duration: Double?

        enum CodingKeys: String, CodingKey { case added, updated, removed, unchanged, failed, duration }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            added = (try? c.decode(Int.self, forKey: .added)) ?? 0
            updated = (try? c.decode(Int.self, forKey: .updated)) ?? 0
            removed = (try? c.decode(Int.self, forKey: .removed)) ?? 0
            unchanged = (try? c.decode(Int.self, forKey: .unchanged)) ?? 0
            failed = (try? c.decode(Int.self, forKey: .failed)) ?? 0
            duration = try? c.decode(Double.self, forKey: .duration)
        }
    }

    /// "idle" | "scanning" | "error"
    let state: String
    let running: Bool
    let lastError: String?
    let startedAt: Int
    let finishedAt: Int
    let last: Counters?

    enum CodingKeys: String, CodingKey {
        case state, running, scanning, last
        case lastError = "last_error"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = (try? c.decode(String.self, forKey: .state)) ?? "idle"
        let running = (try? c.decode(Bool.self, forKey: .running)) ?? (try? c.decode(Bool.self, forKey: .scanning))
        self.running = running ?? (state == "scanning")
        let err = try? c.decode(String.self, forKey: .lastError)
        lastError = err?.isEmpty == false ? err : nil
        startedAt = (try? c.decode(Int.self, forKey: .startedAt)) ?? 0
        finishedAt = (try? c.decode(Int.self, forKey: .finishedAt)) ?? 0
        last = try? c.decode(Counters.self, forKey: .last)
    }
}

// MARK: - Listening summary (album / artist pages)

/// The `listening` object of POST /album and GET /artist/<hash>. It replaced the older `stats` list.
struct ListeningSummary: Decodable, Equatable {
    struct Rank: Decodable, Equatable {
        let position: Int
        let total: Int
    }

    struct TopItem: Decodable, Equatable {
        let title: String?
        let image: String?
        let playduration: Int?
    }

    let playduration: Int
    let playcount: Int
    let lastplayedAgo: String?
    let rank: Rank?
    let topAlbum: TopItem?
    let topTrack: TopItem?

    enum CodingKeys: String, CodingKey {
        case playduration, playcount, rank
        case lastplayedAgo = "lastplayed_ago"
        case topAlbum = "top_album"
        case topTrack = "top_track"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playduration = (try? c.decode(Int.self, forKey: .playduration)) ?? 0
        playcount = (try? c.decode(Int.self, forKey: .playcount)) ?? 0
        lastplayedAgo = try? c.decode(String.self, forKey: .lastplayedAgo)
        rank = try? c.decode(Rank.self, forKey: .rank)
        topAlbum = try? c.decode(TopItem.self, forKey: .topAlbum)
        topTrack = try? c.decode(TopItem.self, forKey: .topTrack)
    }

    /// Cards for StatsRow. Nothing when the page was never played.
    var stats: [ArtistStat] {
        guard playcount > 0 else { return [] }
        var out: [ArtistStat] = [
            ArtistStat(cssclass: "play_duration", value: Self.formatDuration(playduration),
                       text: String(localized: "stats.listened", defaultValue: "listened"), image: nil),
            ArtistStat(cssclass: "played", value: "\(playcount)",
                       text: String(localized: "stats.plays", defaultValue: "plays"), image: nil),
        ]
        if let rank {
            out.append(ArtistStat(cssclass: "rank", value: "#\(rank.position)",
                                  text: String(localized: "stats.rankOf", defaultValue: "of \(rank.total)"), image: nil))
        }
        if let t = topTrack, let title = t.title {
            out.append(ArtistStat(cssclass: "toptrack", value: title,
                                  text: String(localized: "stats.topTrack", defaultValue: "top track"), image: t.image))
        }
        if let a = topAlbum, let title = a.title {
            out.append(ArtistStat(cssclass: "topalbum", value: title,
                                  text: String(localized: "stats.topAlbum", defaultValue: "top album"), image: a.image))
        }
        if let ago = lastplayedAgo, !ago.isEmpty {
            out.append(ArtistStat(cssclass: "lastplayed", value: ago,
                                  text: String(localized: "stats.lastPlayed", defaultValue: "last played"), image: nil))
        }
        return out
    }

    static func formatDuration(_ seconds: Int) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute, .second]
        f.unitsStyle = .abbreviated
        f.maximumUnitCount = 2
        return f.string(from: TimeInterval(max(0, seconds))) ?? "\(seconds)s"
    }
}
