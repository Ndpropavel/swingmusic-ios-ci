import AVFoundation
import Testing
@testable import Swing_Music_Client

// Interruptions and the queue restored after a relaunch.
struct PlayerSystemTests {
    @Test func aCallEndingWithShouldResumeResumes() {
        #expect(AudioPlayer.shouldResume(afterInterruptionWith: [.shouldResume], wasPlaying: true))
    }

    // Another app took over audio: iOS leaves out shouldResume and the player must stay quiet.
    @Test func anInterruptionWithoutShouldResumeStaysPaused() {
        #expect(!AudioPlayer.shouldResume(afterInterruptionWith: [], wasPlaying: true))
        #expect(!AudioPlayer.shouldResume(afterInterruptionWith: nil, wasPlaying: true))
    }

    @Test func aPausedPlayerIsNotStartedByAnInterruptionEnding() {
        #expect(!AudioPlayer.shouldResume(afterInterruptionWith: [.shouldResume], wasPlaying: false))
    }

    @Test func aRestoredTrackResumesWhereItWas() {
        #expect(AudioPlayer.resumePosition(83.5, duration: 240) == 83.5)
    }

    @Test func positionsNearTheEdgesStartFromTheTop() {
        #expect(AudioPlayer.resumePosition(2, duration: 240) == nil)
        #expect(AudioPlayer.resumePosition(237, duration: 240) == nil)
        #expect(AudioPlayer.resumePosition(.nan, duration: 240) == nil)
    }

    @Test func anUnknownDurationStillResumes() {
        #expect(AudioPlayer.resumePosition(30, duration: 0) == 30)
    }
}
