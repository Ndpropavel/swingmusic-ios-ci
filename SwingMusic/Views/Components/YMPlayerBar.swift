import SwiftUI

// Плеер-бар в стиле Яндекс Музыки: слева трек, по центру транспорт.
// Висит над контентом, пока есть что играть.
struct YMPlayerBar: View {
    @Environment(AppState.self) var state
    @State private var showQueue = false

    private var player: AudioPlayer { state.player }

    var body: some View {
        Group {
            if let track = player.current {
                bar(track)
            }
        }
    }

    private func bar(_ track: Track) -> some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.12))
                    Capsule()
                        .fill(Color.appAccent)
                        .frame(width: YMPlayerLayout.progressWidth(
                            total: player.total, time: player.time, width: geo.size.width))
                }
            }
            .frame(height: 2)
            .padding(.horizontal, 12)

            HStack(spacing: 12) {
                artwork(track)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    // Остаток трека рядом с названием, как в Яндекс Музыке.
                    Text(track.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
                transport
                Spacer(minLength: 8)

                Text(YMPlayerLayout.timeLabel(player.time))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)

                Button { showQueue = true } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 17))
                            .foregroundStyle(.primary)
                        let up = YMPlayerLayout.upcomingCount(queueSize: player.queue.count, index: player.index)
                        if up > 0 {
                            Text("\(up)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.appAccent)
                                .offset(x: 6, y: -6)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Queue")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
        .sheet(isPresented: $showQueue) { QueueDrawer() }
    }

    private func artwork(_ track: Track) -> some View {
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
    }

    private var transport: some View {
        HStack(spacing: 20) {
            Button { player.prev() } label: {
                Image(systemName: "backward.fill").font(.system(size: 15))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Previous"))

            Button { player.toggle() } label: {
                Image(systemName: player.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 22))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.playing ? Text("Pause") : Text("Play"))

            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 15))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Next"))
        }
        .foregroundStyle(.primary)
    }
}
