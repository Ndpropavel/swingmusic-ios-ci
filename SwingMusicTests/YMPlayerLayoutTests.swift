import Foundation
import Testing
@testable import Swing_Music_Client

struct YMPlayerLayoutTests {
    @Test func progressFollowsThePlayhead() {
        #expect(YMPlayerLayout.progressWidth(total: 200, time: 50, width: 300) == 75)
        #expect(YMPlayerLayout.progressWidth(total: 200, time: 0, width: 300) == 0)
        #expect(YMPlayerLayout.progressWidth(total: 200, time: 200, width: 300) == 300)
    }

    // Поток без известной длительности: полоса пустая, деления на ноль нет.
    @Test func unknownDurationLeavesTheBarEmpty() {
        #expect(YMPlayerLayout.progressWidth(total: 0, time: 12, width: 300) == 0)
        #expect(YMPlayerLayout.progressWidth(total: 0, time: 0, width: 0) == 0)
    }

    // Дрожание позиции за конец трека не должно переполнять полосу.
    @Test func theBarNeverOverflows() {
        #expect(YMPlayerLayout.progressWidth(total: 100, time: 180, width: 300) == 300)
        #expect(YMPlayerLayout.progressWidth(total: 100, time: -5, width: 300) == 0)
    }

    @Test func timeLabelsReadLikeAPlayer() {
        #expect(YMPlayerLayout.timeLabel(0) == "0:00")
        #expect(YMPlayerLayout.timeLabel(65) == "1:05")
        #expect(YMPlayerLayout.timeLabel(3725) == "1:02:05")
        #expect(YMPlayerLayout.timeLabel(.nan) == "0:00")
        #expect(YMPlayerLayout.timeLabel(-3) == "0:00")
    }

    @Test func upcomingCountStopsAtTheEndOfTheQueue() {
        #expect(YMPlayerLayout.upcomingCount(queueSize: 10, index: 0) == 9)
        #expect(YMPlayerLayout.upcomingCount(queueSize: 10, index: 9) == 0)
        #expect(YMPlayerLayout.upcomingCount(queueSize: 0, index: 0) == 0)
        #expect(YMPlayerLayout.upcomingCount(queueSize: 5, index: 99) == 0)
    }
}
