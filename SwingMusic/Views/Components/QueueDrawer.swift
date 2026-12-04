import SwiftUI

// Очередь воспроизведения: то, что сейчас играет, затем следующие треки.
struct QueueDrawer: View {
    @Environment(AppState.self) var state
    @Environment(\.dismiss) private var dismiss

    private var player: AudioPlayer { state.player }

    var body: some View {
        NavigationStack {
            List {
                if let current = player.current {
                    Section("Now playing") {
                        row(current, playingNow: true)
                    }
                }

                let upcoming = upcomingTracks
                if !upcoming.isEmpty {
                    Section("Next") {
                        ForEach(Array(upcoming.enumerated()), id: \.element.id) { _, track in
                            row(track, playingNow: false)
                        }
                    }
                }

                if player.current == nil && upcoming.isEmpty {
                    Section {
                        Text("Queue is empty")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // Всё, что после текущего индекса; при зацикливании — по кругу не показываем,
    // это сбивает с толку сильнее, чем помогает.
    private var upcomingTracks: [Track] {
        let q = player.queue
        guard !q.isEmpty else { return [] }
        let start = min(player.index + 1, q.count)
        guard start < q.count else { return [] }
        return Array(q[start...])
    }

    private func row(_ track: Track, playingNow: Bool) -> some View {
        Button {
            if playingNow {
                dismiss()
            } else {
                // play(track, from:) ставит трек в очередь с нужного места.
                player.play(track, from: player.queue, source: player.source)
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.primary.opacity(0.08))
                    if !track.image.isEmpty, let url = API.shared.img(track.image) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Image(systemName: "music.note").foregroundStyle(.secondary)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    } else {
                        Image(systemName: "music.note").foregroundStyle(.secondary)
                    }
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.weight(playingNow ? .semibold : .regular))
                        .foregroundStyle(playingNow ? Color.appAccent : .primary)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if playingNow {
                    Image(systemName: player.playing ? "waveform" : "pause.fill")
                        .foregroundStyle(Color.appAccent)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
