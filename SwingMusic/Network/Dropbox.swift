import Foundation

// Дропбокс нашего сервера: кидаешь ссылку на трек/альбом/плейлист
// (SoundCloud, Яндекс Музыка), сервер сам качает, ставит теги, обложку и .lrc,
// а дубликаты пропускает.
//
//   POST /api/drop        {"url": "..."}      -> {"id": "...", ...}
//   GET  /api/drop                            -> [job, ...]
//   GET  /api/drop/<id>                       -> job
//
// Задача: {"id","url","state","created_at","tracks":[{"title","artist","status","reason"}]}
// state: queued | running | finished | error;   status трека: done | skip

struct DropTrack: Decodable, Identifiable, Hashable {
    let title: String?
    let artist: String?
    let status: String?
    let reason: String?

    var id: String { "\(artist ?? "")|\(title ?? "")|\(status ?? "")" }
    var isSkipped: Bool { status == "skip" }
}

struct DropJob: Decodable, Identifiable, Hashable {
    let id: String
    let url: String?
    let state: String?
    let error: String?
    let tracks: [DropTrack]?

    var isBusy: Bool { state == "queued" || state == "running" }
    var isFailed: Bool { state == "error" }

    /// Сколько треков реально скачалось и сколько пропущено как дубли.
    var doneCount: Int { (tracks ?? []).filter { $0.status == "done" }.count }
    var skippedCount: Int { (tracks ?? []).filter(\.isSkipped).count }
}

extension API {
    func startDrop(url: String) async throws -> DropJob {
        struct B: Encodable { let url: String }
        return try await post("/api/drop", body: B(url: url))
    }

    func dropJobs() async throws -> [DropJob] {
        try await get("/api/drop")
    }

    func dropJob(_ id: String) async throws -> DropJob {
        try await get("/api/drop/\(id)")
    }
}
