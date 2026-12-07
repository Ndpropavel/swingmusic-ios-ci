import Foundation
import Observation

/// Drives a library rescan: POST /api/scan, then GET /api/scan/status until the scan is over.
@MainActor
@Observable
final class ScanController {
    enum Phase: Equatable {
        case idle
        case starting
        case running
        case finished(ScanStatus.Counters?)
        case failed(String)
    }

    private(set) var phase: Phase = .idle

    var isBusy: Bool { phase == .starting || phase == .running }

    @ObservationIgnored private let startScan: (Bool) async throws -> ScanStart
    @ObservationIgnored private let fetchStatus: () async throws -> ScanStatus
    @ObservationIgnored private let pollInterval: Duration
    /// Polls without ever seeing the scan run before it counts as done (a very fast scan, or a
    /// server that runs it synchronously).
    @ObservationIgnored private let maxQuietPolls: Int
    @ObservationIgnored private let maxPolls: Int

    init(startScan: @escaping (Bool) async throws -> ScanStart = { try await API.shared.startScan(full: $0) },
         fetchStatus: @escaping () async throws -> ScanStatus = { try await API.shared.scanStatus() },
         pollInterval: Duration = .seconds(2),
         maxQuietPolls: Int = 5,
         maxPolls: Int = 1800) {
        self.startScan = startScan
        self.fetchStatus = fetchStatus
        self.pollInterval = pollInterval
        self.maxQuietPolls = maxQuietPolls
        self.maxPolls = maxPolls
    }

    /// Starts a scan and returns once it is over. True when it finished without error.
    @discardableResult
    func run(full: Bool = false) async -> Bool {
        guard !isBusy else { return false }
        phase = .starting
        let before = try? await fetchStatus()
        do {
            _ = try await startScan(full)
        } catch {
            phase = .failed(error.localizedDescription)
            return false
        }
        phase = .running

        var sawRunning = false
        var polls = 0
        while polls < maxPolls {
            polls += 1
            try? await Task.sleep(for: pollInterval)
            if Task.isCancelled { phase = .idle; return false }
            guard let status = try? await fetchStatus() else { continue }
            if status.running {
                sawRunning = true
                continue
            }
            if status.state == "error" {
                phase = .failed(status.lastError ?? String(localized: "scan.failed", defaultValue: "The scan failed on the server."))
                return false
            }
            let changed = status.finishedAt != (before?.finishedAt ?? 0)
            if sawRunning || changed || polls >= maxQuietPolls {
                phase = .finished(status.last)
                return true
            }
        }
        phase = .finished(nil)
        return true
    }

    func reset() { if !isBusy { phase = .idle } }
}
