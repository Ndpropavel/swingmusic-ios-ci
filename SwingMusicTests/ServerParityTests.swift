import Foundation
import Testing
@testable import Swing_Music_Client

// Responses shaped like the Swing Music server in /opt/musicapp/repo (src/swingmusic/api).
struct ServerParityTests {
    // POST /playlists/new → 201 {"playlist": {...}} (api/playlist.py create_playlist).
    @Test func aCreatedPlaylistIsUnwrapped() throws {
        let json = #"{"playlist":{"id":7,"name":"Road trip","image":null,"trackcount":0,"pinned":false}}"#
        let p = try API.decodeCreatedPlaylist(Data(json.utf8))
        #expect(p.id == "7")
        #expect(p.name == "Road trip")
    }

    @Test func aBarePlaylistStillDecodes() throws {
        let p = try API.decodeCreatedPlaylist(Data(#"{"id":"3","name":"Old server"}"#.utf8))
        #expect(p.id == "3")
    }

    // GET /artist/<hash>: `limit` is the top-track count (there is no `tracklimit`).
    @Test func artistQueryUsesTheServersParameterNames() {
        #expect(API.artistQuery["limit"] == "5")
        #expect(API.artistQuery["all"] == "true")
        #expect(API.artistQuery["tracklimit"] == nil)
    }

    // GET /artist/<hash> sends `listening` (utils/stats.py listening_summary), not `stats`.
    @Test func artistListeningBecomesStatCards() throws {
        let json = """
        {
          "artist": {"artisthash": "a1", "name": "Artist", "image": "a1.webp"},
          "tracks": [],
          "albums": {"albums": [], "singles_and_eps": [], "appearances": [], "compilations": []},
          "listening": {
            "playduration": 5400, "playcount": 42, "lastplayed": 1733580000,
            "lastplayed_ago": "2 days ago",
            "rank": {"position": 3, "total": 120, "of": "artists"},
            "top_album": {"albumhash": "al1", "title": "Album", "image": "al1.webp", "artist": "Artist", "playduration": 3000},
            "top_track": {"trackhash": "t1", "title": "Song", "image": "al1.webp", "playduration": 900}
          }
        }
        """
        let d = try JSONDecoder().decode(ArtistDetail.self, from: Data(json.utf8))
        let stats = try #require(d.stats)
        #expect(stats.map(\.cssclass) == ["play_duration", "played", "rank", "toptrack", "topalbum", "lastplayed"])
        #expect(stats[1].value == "42")
        #expect(stats[2].value == "#3")
        #expect(stats[3].value == "Song")
        #expect(stats[3].image == "al1.webp")
    }

    @Test func anUnplayedPageHasNoStatCards() throws {
        let json = #"{"playduration":0,"playcount":0,"lastplayed":0,"lastplayed_ago":null,"rank":null,"top_album":null,"top_track":null}"#
        let summary = try JSONDecoder().decode(ListeningSummary.self, from: Data(json.utf8))
        #expect(summary.stats.isEmpty)
    }

    // POST /album: {"info", "tracks", "listening" (may be null), ...}.
    @Test func albumDetailReadsListeningAndToleratesNull() throws {
        let json = """
        {"info": {"albumhash": "al1", "title": "Album", "image": "al1.webp", "is_favorite": true},
         "tracks": [{"trackhash": "t1", "title": "Song", "image": "al1.webp"}],
         "listening": null, "extra": {"track_total": 1, "avg_bitrate": 320}, "copyright": "",
         "more_from": {}, "other_versions": []}
        """
        let d = try JSONDecoder().decode(AlbumDetail.self, from: Data(json.utf8))
        #expect(d.info.isFavorite == true)
        #expect(d.tracks.count == 1)
        #expect(d.stats == nil)
    }

    // GET /api/scan/status (library/scanner.py ScannerService.status).
    @Test func scanStatusDecodes() throws {
        let json = """
        {"state":"idle","running":false,"scanning":false,"last_error":"","started_at":1733580000,
         "finished_at":1733580042,"last":{"added":3,"updated":1,"removed":0,"unchanged":900,"failed":0,"duration":41.2},
         "interval_minutes":60.0}
        """
        let s = try JSONDecoder().decode(ScanStatus.self, from: Data(json.utf8))
        #expect(s.running == false)
        #expect(s.lastError == nil)
        #expect(s.finishedAt == 1733580042)
        #expect(s.last?.added == 3)
    }

    @Test func aScanThatNeverRanHasNoCounters() throws {
        let s = try JSONDecoder().decode(ScanStatus.self, from: Data(#"{"state":"scanning","running":true,"last":null}"#.utf8))
        #expect(s.running)
        #expect(s.last == nil)
    }

    @Test func scanStartDecodes() throws {
        let s = try JSONDecoder().decode(ScanStart.self, from: Data(#"{"status":"started","force":false}"#.utf8))
        #expect(!s.alreadyRunning)
        let busy = try JSONDecoder().decode(ScanStart.self, from: Data(#"{"status":"running","msg":"scan in progress"}"#.utf8))
        #expect(busy.alreadyRunning)
    }
}
