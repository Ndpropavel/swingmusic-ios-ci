import Foundation
import Testing
@testable import Swing_Music_Client

// Shapes from src/swingmusic/library/drop/queue.py (Job.as_dict / JobTrack.as_dict) and api/drop.py.
struct DropboxTests {
    private func job(_ json: String) throws -> DropJob {
        try JSONDecoder().decode(DropJob.self, from: Data(json.utf8))
    }

    @Test func aFinishedJobCountsWhatLandedAndWhatWasSkipped() throws {
        let j = try job(#"""
        {"id":"bdb0469326ab","url":"https://music.yandex.ru/album/1","state":"finished",
         "total":3,"done":3,"error":"","created_at":1733580000,"started_at":1733580001,"finished_at":1733580090,
         "counters":{"done":1,"skip":1,"error":1,"wait":0},
         "tracks":[{"n":1,"artist":"Скриптонит","title":"Аргумент 3","status":"done","reason":"","detail":[]},
                   {"n":2,"artist":"Скриптонит","title":"Положение","status":"skip","reason":"already in library","detail":[]},
                   {"n":3,"artist":"Скриптонит","title":"Танцуй сама","status":"error","reason":"download failed","detail":["HTTP 451"]}]}
        """#)

        #expect(!j.isBusy)
        #expect(!j.isFailed)
        #expect(j.error == nil)
        #expect(j.doneCount == 1)
        #expect(j.skippedCount == 1)
        #expect(j.failedCount == 1)
        #expect(j.progress == 1)
        #expect(j.host == "music.yandex.ru")
        #expect(j.tracks?.map(\.status) == [.done, .skip, .error])
        #expect(j.tracks?.last?.detail == ["HTTP 451"])
    }

    @Test func resolvingAndDownloadingAreBusy() throws {
        let resolving = try job(#"{"id":"x","url":"https://soundcloud.com/a/b","state":"resolving","total":0,"done":0}"#)
        #expect(resolving.isBusy)
        #expect(resolving.progress == nil)

        let downloading = try job(#"{"id":"x","url":"u","state":"downloading","total":4,"done":1}"#)
        #expect(downloading.isBusy)
        #expect(downloading.progress == 0.25)
    }

    @Test func anErroredJobSurfacesTheMessage() throws {
        let j = try job(#"{"id":"x","url":"u","state":"error","error":"unsupported link"}"#)

        #expect(j.isFailed)
        #expect(!j.isBusy)
        #expect(j.error == "unsupported link")
    }

    // GET /api/drop wraps the list: {"jobs": [...]} — and leaves out "tracks".
    @Test func theJobListIsUnwrapped() throws {
        let data = Data(#"""
        {"jobs":[{"id":"a","url":"https://music.yandex.ru/album/1","state":"queued","total":0,"done":0,
                  "counters":{"done":0,"skip":0,"error":0,"wait":0}},
                 {"id":"b","url":"https://soundcloud.com/x","state":"finished","total":2,"done":2,
                  "counters":{"done":2,"skip":0,"error":0,"wait":0}}]}
        """#.utf8)

        let jobs = try API.decodeDropJobs(data)
        #expect(jobs.map(\.id) == ["a", "b"])
        #expect(jobs[0].tracks == nil)
        #expect(jobs[1].doneCount == 2)
    }

    // POST /api/drop answers {"job_id", "id", "state"}.
    @Test func theCreateAnswerDecodesAsAJob() throws {
        let j = try job(#"{"job_id":"c0ffee","id":"c0ffee","state":"queued"}"#)
        #expect(j.id == "c0ffee")
        #expect(j.isBusy)
    }

    @Test func countersAreRebuiltFromTracksWhenMissing() throws {
        let j = try job(#"""
        {"id":"x","url":"u","state":"downloading","total":2,"done":1,
         "tracks":[{"n":1,"artist":"A","title":"T","status":"done"},{"n":2,"artist":"A","title":"U","status":"wait"}]}
        """#)
        #expect(j.counters.done == 1)
        #expect(j.counters.wait == 1)
    }

    @Test func onlyWebLinksCanBeSent() {
        #expect(API.isDropLink("https://music.yandex.ru/album/123"))
        #expect(API.isDropLink("  https://soundcloud.com/artist/track \n"))
        #expect(!API.isDropLink("music.yandex.ru/album/123"))
        #expect(!API.isDropLink("ftp://example.com/a"))
        #expect(!API.isDropLink("hello"))
    }
}
