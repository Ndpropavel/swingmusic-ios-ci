import SwiftUI

/// Settings → Library: rescan the music folders on the server (POST /api/scan).
struct LibraryScanSection: View {
    @Environment(AppState.self) private var state
    @State private var scanner = ScanController()
    @State private var confirmFull = false

    var body: some View {
        Section {
            Button {
                Task { await scan(full: false) }
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(.blue)
                        .frame(width: 28)
                    Text("Scan Library")
                    Spacer()
                    if scanner.isBusy { ProgressView() }
                }
            }
            .disabled(scanner.isBusy)
            .accessibilityHint(Text("Looks for new, changed and removed files in your music folders"))

            Button {
                confirmFull = true
            } label: {
                HStack {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(.blue)
                        .frame(width: 28)
                    Text("Full Rescan")
                }
            }
            .disabled(scanner.isBusy)

            if let line = statusLine {
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(isFailure ? Color.red : Color.secondary)
            }
        } header: {
            Text("Library")
        } footer: {
            Text("A full rescan re-reads the tags of every file, which takes longer.")
        }
        .confirmationDialog(Text("Re-read the tags of every file?"), isPresented: $confirmFull, titleVisibility: .visible) {
            Button("Full Rescan") { Task { await scan(full: true) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var isFailure: Bool {
        if case .failed = scanner.phase { return true }
        return false
    }

    private var statusLine: String? {
        switch scanner.phase {
        case .idle:
            return nil
        case .starting, .running:
            return String(localized: "scan.running", defaultValue: "Scanning…")
        case .finished(let counters):
            guard let c = counters else {
                return String(localized: "scan.done", defaultValue: "Scan finished.")
            }
            return String(localized: "scan.summary",
                          defaultValue: "Scan finished: \(c.added) added, \(c.updated) updated, \(c.removed) removed.")
        case .failed(let message):
            return message
        }
    }

    private func scan(full: Bool) async {
        if await scanner.run(full: full) {
            await state.loadAlbums(force: true)
            await state.loadArtists(force: true)
            await state.loadHome()
        }
    }
}
