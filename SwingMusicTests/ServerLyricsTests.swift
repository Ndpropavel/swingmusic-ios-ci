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
