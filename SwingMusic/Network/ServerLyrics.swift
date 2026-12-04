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
    let lines: [ServerLyricsLine]

    var isFound: Bool { status == "ok" && !lines.isEmpty }
}

extension API {
    /// Текст песни, который наш сервер отдаёт по trackhash (или pathhash/filename).
    func serverLyrics(id: String) async throws -> ServerLyricsResponse {
        try await get("/api/lyrics/\(id)")
    }
}
