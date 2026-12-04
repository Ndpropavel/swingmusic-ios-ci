import Foundation
import Testing
@testable import Swing_Music_Client

// Ответы дропбокса: задача со списком треков, статусы done/skip/error.
struct DropboxTests {
    private func job(_ json: String) throws -> DropJob {
        try JSONDecoder().decode(DropJob.self, from: Data(json.utf8))
    }

    @Test func aFinishedJobCountsWhatLandedAndWhatWasSkipped() throws {
        let j = try job(#"""
        {"id":"bdb0469326","url":"https://music.yandex.ru/album/1",
         "state":"finished",
         "tracks":[{"title":"Аргумент 3","artist":"Скриптонит","status":"done"},
                   {"title":"Положение","artist":"Скриптонит","status":"skip","reason":"already in library"}]}
        """#)

        #expect(j.isBusy == false)
        #expect(j.isFailed == false)
        #expect(j.doneCount == 1)
        #expect(j.skippedCount == 1)
        #expect(j.tracks?.first?.isSkipped == false)
        #expect(j.tracks?.last?.isSkipped == true)
    }

    @Test func aQueuedJobIsBusy() throws {
        let j = try job(#"{"id":"x","state":"queued"}"#)

        #expect(j.isBusy)
        #expect(j.tracks == nil)
        #expect(j.doneCount == 0)
    }

    @Test func anErroredJobSurfacesTheMessage() throws {
        let j = try job(#"{"id":"x","state":"error","error":"unsupported link"}"#)

        #expect(j.isFailed)
        #expect(j.error == "unsupported link")
    }
}
