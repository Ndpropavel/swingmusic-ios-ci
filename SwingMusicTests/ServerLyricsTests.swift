import Foundation
import Testing
@testable import Swing_Music_Client

// /api/lyrics/<id> нашего сервера отдаёт строки в двух формах:
// объектами {"time": ms, "text": "..."} и просто строками.
struct ServerLyricsTests {
    private func decode(_ json: String) throws -> ServerLyricsResponse {
        try JSONDecoder().decode(ServerLyricsResponse.self, from: Data(json.utf8))
    }

    @Test func timedLinesAreDecoded() throws {
        let r = try decode(#"""
        {"status":"ok","format":"lrc","synced":true,"source":"yandex",
         "lines":[{"time":1000,"text":"hello"},{"time":5050,"text":"world"}]}
        """#)

        #expect(r.isFound)
        #expect(r.synced == true)
        #expect(r.lines.count == 2)
        #expect(r.lines[0].time == 1000)
        #expect(r.lines[0].text == "hello")
        #expect(r.lines[1].time == 5050)
    }

    @Test func plainStringLinesAreDecoded() throws {
        let r = try decode(#"{"status":"ok","format":"plain","lines":["first","second"]}"#)

        #expect(r.isFound)
        #expect(r.lines.map(\.text) == ["first", "second"])
        #expect(r.lines[0].time == nil)
    }

    @Test func aMissingLyricsAnswerIsNotAFailure() throws {
        let r = try decode(#"{"status":"not_found","lines":[]}"#)

        #expect(!r.isFound)
        #expect(r.lines.isEmpty)
    }

    // Сервер иногда отдаёт время числом с плавающей точкой — не должно ронять декодер.
    @Test func fractionalTimesAreAccepted() throws {
        let r = try decode(#"{"status":"ok","lines":[{"time":1234.5,"text":"x"}]}"#)

        #expect(r.lines[0].time == 1234.5)
    }
}

// Converting the server's answer into the player's lines (times are milliseconds).
struct ServerLyricsParsingTests {
    private func decode(_ json: String) throws -> ServerLyricsResponse {
        try JSONDecoder().decode(ServerLyricsResponse.self, from: Data(json.utf8))
    }

    @Test func syncedLinesBecomeSecondsInOrder() throws {
        let r = try decode(#"""
        {"status":"ok","format":"lrc","synced":true,"source":"file","copyright":"",
         "lines":[{"index":1,"time":5050,"text":"second"},{"index":0,"time":1000,"text":"first"},
                  {"index":2,"time":7000,"text":"   "}]}
        """#)

        let parsed = try #require(r.parsed(trackDuration: 200))
        #expect(parsed.synced)
        #expect(parsed.lines.map(\.text) == ["first", "second"])
        #expect(parsed.lines[0].time == 1.0)
        #expect(parsed.lines[1].time == 5.05)
        #expect(parsed.copyright == nil)
    }

    @Test func plainLyricsAreSpreadOverTheTrack() throws {
        let r = try decode(#"""
        {"status":"ok","format":"plain","synced":false,"source":"yandex","copyright":"© Label",
         "lines":[{"index":0,"text":"a"},{"index":1,"text":"b"},{"index":2,"text":"c"},{"index":3,"text":"d"}]}
        """#)

        let parsed = try #require(r.parsed(trackDuration: 200))
        #expect(!parsed.synced)
        #expect(parsed.lines.map(\.time) == [0, 50, 100, 150])
        #expect(parsed.copyright == "© Label")
    }

    // "synced": true but no times on the lines: treated as plain text rather than all at 0:00.
    @Test func syncedWithoutTimesFallsBackToPlain() throws {
        let r = try decode(#"{"status":"ok","format":"lrc","synced":true,"lines":["x","y"]}"#)

        #expect(!r.isSynced)
        #expect(r.parsed(trackDuration: 10)?.lines.map(\.time) == [0, 5])
    }

    @Test func notFoundParsesToNothing() throws {
        let r = try decode(#"{"status":"not_found","format":"plain","synced":false,"source":"","copyright":"","lines":[],"reason":"track_not_found"}"#)

        #expect(r.parsed() == nil)
    }

    @Test func onlineProvidersAreOffByDefault() {
        let key = LyricsSettings.onlineProvidersKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        UserDefaults.standard.removeObject(forKey: key)

        #expect(!LyricsSettings.onlineProvidersEnabled)
    }
}
