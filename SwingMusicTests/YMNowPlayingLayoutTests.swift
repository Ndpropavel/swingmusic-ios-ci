import CoreGraphics
import Testing
@testable import Swing_Music_Client

struct YMNowPlayingLayoutTests {
    @Test func coverTakesTheAvailableWidth() {
        #expect(YMNowPlayingLayout.coverSide(availableWidth: 326, topSpace: 700, bottomSpace: 300) == 326)
    }

    // На низком экране обложка ужимается по высоте, а не уезжает под кнопки.
    @Test func coverShrinksOnAShortScreen() {
        #expect(YMNowPlayingLayout.coverSide(availableWidth: 326, topSpace: 470, bottomSpace: 300) == 170)
    }

    // Высоты не хватает даже на ноль — обложки нет, но и отрицательной стороны тоже.
    @Test func coverNeverGoesNegative() {
        #expect(YMNowPlayingLayout.coverSide(availableWidth: 326, topSpace: 300, bottomSpace: 420) == 0)
        #expect(YMNowPlayingLayout.coverSide(availableWidth: -10, topSpace: 700, bottomSpace: 300) == 0)
    }

    @Test func progressFollowsThePlayhead() {
        #expect(YMNowPlayingLayout.progressFraction(total: 200, time: 50) == 0.25)
        #expect(YMNowPlayingLayout.progressFraction(total: 200, time: 400) == 1)
        #expect(YMNowPlayingLayout.progressFraction(total: 200, time: -3) == 0)
        #expect(YMNowPlayingLayout.progressFraction(total: 0, time: 12) == 0)
        #expect(YMNowPlayingLayout.progressFraction(total: 200, time: .nan) == 0)
    }

    @Test func devicePillSaysIPhoneOrThisIPhone() {
        #expect(YMNowPlayingLayout.deviceName(isCellular: true) == "iPhone")
        #expect(YMNowPlayingLayout.deviceName(isCellular: false) == "This iPhone")
    }
}
