import Foundation
import Testing
@testable import Swing_Music_Client

@MainActor
struct ScanControllerTests {
    // Fixtures are literals: a decode failure here is a broken test.
    private func status(_ json: String) -> ScanStatus {
        try! JSONDecoder().decode(ScanStatus.self, from: Data(json.utf8))
    }

    /// Hands out the given statuses in order, repeating the last one.
    private final class Script: @unchecked Sendable {
        var statuses: [ScanStatus]
        var started: [Bool] = []
        init(_ statuses: [ScanStatus]) { self.statuses = statuses }
        func next() -> ScanStatus { statuses.count > 1 ? statuses.removeFirst() : statuses[0] }
    }

    @Test func aScanRunsUntilTheServerReportsItDone() async {
        let idleBefore = status(#"{"state":"idle","running":false,"finished_at":100}"#)
        let running = status(#"{"state":"scanning","running":true,"finished_at":100}"#)
        let done = status(#"{"state":"idle","running":false,"finished_at":200,"last":{"added":2,"updated":0,"removed":1,"unchanged":5,"failed":0}}"#)
        let script = Script([idleBefore, running, running, done])
        let c = ScanController(
            startScan: { full in script.started.append(full); return ScanStart(status: "started", force: full) },
            fetchStatus: { script.next() },
            pollInterval: .milliseconds(1))

        let ok = await c.run(full: true)

        #expect(ok)
        #expect(script.started == [true])
        guard case .finished(let counters) = c.phase else { Issue.record("not finished: \(c.phase)"); return }
        #expect(counters?.added == 2)
        #expect(counters?.removed == 1)
    }

    @Test func aServerSideErrorIsReported() async {
        let idle = status(#"{"state":"idle","running":false}"#)
        let failed = status(#"{"state":"error","running":false,"last_error":"disk not mounted"}"#)
        let script = Script([idle, failed])
        let c = ScanController(startScan: { _ in ScanStart(status: "started", force: false) },
                               fetchStatus: { script.next() },
                               pollInterval: .milliseconds(1))

        let ok = await c.run()

        #expect(!ok)
        #expect(c.phase == .failed("disk not mounted"))
    }

    @Test func aRefusedStartIsReported() async {
        let c = ScanController(startScan: { _ in throw APIError.server(403, message: "Admins only") },
                               fetchStatus: { throw APIError.server(404) },
                               pollInterval: .milliseconds(1))

        let ok = await c.run()

        #expect(!ok)
        #expect(c.phase == .failed("Admins only"))
    }

    // A scan too quick to be seen running still ends: after a few quiet polls.
    @Test func aScanTooFastToSeeStillFinishes() async {
        let idle = status(#"{"state":"idle","running":false,"finished_at":100}"#)
        let c = ScanController(startScan: { _ in ScanStart(status: "started", force: false) },
                               fetchStatus: { idle },
                               pollInterval: .milliseconds(1),
                               maxQuietPolls: 3)

        let ok = await c.run()

        #expect(ok)
        #expect(!c.isBusy)
    }
}
