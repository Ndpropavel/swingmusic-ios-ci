import Foundation
import Testing
@testable import Swing_Music_Client

struct YMArtistSubtitleTests {
    @Test func theWholeSummaryReadsAtAGlance() {
        #expect(YMArtistSubtitle.text(albumCount: 12, trackCount: 143, durationSeconds: 29560)
                == "12 albums · 143 tracks · 8:12:40")
    }

    @Test func singularsAreSingular() {
        #expect(YMArtistSubtitle.text(albumCount: 1, trackCount: 1, durationSeconds: nil)
                == "1 album · 1 track")
    }

    // Что сервер не прислал — того в подписи нет.
    @Test func missingPartsAreSkipped() {
        #expect(YMArtistSubtitle.text(albumCount: nil, trackCount: 7, durationSeconds: nil) == "7 tracks")
        #expect(YMArtistSubtitle.text(albumCount: 0, trackCount: 0, durationSeconds: 0) == "")
    }

    @Test func longDurationsDropTheHoursWhenTheyAreZero() {
        #expect(YMArtistSubtitle.longDuration(760) == "12:40")
        #expect(YMArtistSubtitle.longDuration(3600) == "1:00:00")
        #expect(YMArtistSubtitle.longDuration(0) == "0:00")
    }

    // Десять альбомов — всё влезает, обрезки нет.
    @Test func tenAlbumsFitWithoutAMoreHint() {
        let albums = Array(1...10)
        let page = YMArtistSubtitle.visibleAlbums(albums)

        #expect(page.shown == albums)
        #expect(page.hasMore == false)
    }

    @Test func moreThanTenAreCutWithAHint() {
        let page = YMArtistSubtitle.visibleAlbums(Array(1...14))

        #expect(page.shown.count == 10)
        #expect(page.hasMore)
        #expect(page.shown.last == 10)
    }
}
