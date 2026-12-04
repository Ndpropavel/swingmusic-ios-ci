import Foundation
import Testing
@testable import Swing_Music_Client

struct YMNowPlayingTextTests {
    @Test func aSingleArtistStaysAsItIs() {
        #expect(YMNowPlayingText.artistLine(artists: ["Скриптонит"]) == "Скриптонит")
    }

    // Фиты перечисляются через запятую, как в Яндекс Музыке.
    @Test func featuresAreListed() {
        #expect(YMNowPlayingText.artistLine(artists: ["Скриптонит", "Truwer", "Jillzay"])
                == "Скриптонит, Truwer, Jillzay")
    }

    @Test func emptyNamesAreDropped() {
        #expect(YMNowPlayingText.artistLine(artists: ["  ", "Truwer", ""]) == "Truwer")
    }

    // Совсем без исполнителей — подпись, а не пустая строка.
    @Test func noArtistFallsBackToUnknown() {
        #expect(YMNowPlayingText.artistLine(artists: []) == "Unknown Artist")
        #expect(YMNowPlayingText.artistLine(artists: ["", "   "]) == "Unknown Artist")
    }

    @Test func titleAndAlbumAreJoined() {
        #expect(YMNowPlayingText.titleLine(title: "Положение", album: "Уроборос")
                == "Положение · Уроборос")
    }

    // Пустой альбом не должен оставлять висящую точку.
    @Test func aMissingAlbumLeavesNoDanglingDot() {
        #expect(YMNowPlayingText.titleLine(title: "Положение", album: "") == "Положение")
        #expect(YMNowPlayingText.titleLine(title: "Поло", album: "  ") == "Поло")
    }
}
