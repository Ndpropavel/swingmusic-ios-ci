import Foundation
import Testing
@testable import Swing_Music_Client

struct YMAlbumSubtitleTests {
    // Сервер прислал и количество, и дату, и длительность — берём всё как есть.
    @Test func theFullSubtitleReadsLikeYandex() {
        let date = 1609459200 // 2021-01-01
        let text = YMAlbumSubtitle.text(
            trackCount: 12, loadedTracks: 12, date: date,
            serverDuration: 2892, trackDurations: [])

        #expect(text == "12 tracks · 2021 · 48:12")
    }

    // Сервер молчит про количество — считаем по загруженным трекам.
    @Test func theCountFallsBackToTheLoadedTracks() {
        let text = YMAlbumSubtitle.text(
            trackCount: nil, loadedTracks: 7, date: nil,
            serverDuration: nil, trackDurations: [180, 200, 220])

        #expect(text == "7 tracks · 10:00")
    }

    // Длительности в метаданных нет — складываем треки.
    @Test func theDurationIsSummedFromTheTracks() {
        #expect(YMAlbumSubtitle.totalSeconds(serverDuration: nil, trackDurations: [100, 200, 300]) == 600)
        #expect(YMAlbumSubtitle.totalSeconds(serverDuration: 0, trackDurations: [100, 200]) == 300)
    }

    @Test func aSingleTrackIsSingular() {
        let text = YMAlbumSubtitle.text(
            trackCount: 1, loadedTracks: 1, date: nil,
            serverDuration: 125, trackDurations: [])

        #expect(text == "1 track · 2:05")
    }

    // Пустой альбом: ни количества, ни длительности — пустая строка, а не «0 tracks».
    @Test func anEmptyAlbumHasNoSubtitle() {
        #expect(YMAlbumSubtitle.text(
            trackCount: nil, loadedTracks: 0, date: nil,
            serverDuration: nil, trackDurations: []) == "")
        #expect(YMAlbumSubtitle.totalSeconds(serverDuration: nil, trackDurations: []) == nil)
    }

    @Test func missingTracksLeaveOnlyTheYear() {
        let date = 1609459200
        #expect(YMAlbumSubtitle.text(
            trackCount: nil, loadedTracks: 0, date: date,
            serverDuration: nil, trackDurations: []) == "2021")
    }
}
