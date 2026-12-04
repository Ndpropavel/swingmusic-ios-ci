import SwiftUI

// Полноэкранный «Сейчас играет» в стиле Яндекс Музыки: размытый фон из обложки,
// крупная обложка, название и исполнитель, тонкий прогресс, транспорт по центру
// и ряд вторичных действий (лайк, текст, очередь, эквалайзер).
struct YMNowPlayingView: View {
    @Environment(AppState.self) var state
    @Environment(\.dismiss) private var dismiss
    @State private var showQueue = false

    private var player: AudioPlayer { state.player }
    private var track: Track? { player.current }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                if let track {
                    cover(track)
                        .padding(.horizontal, 40)
                    titles(track)
                        .padding(.top, 28)
                        .padding(.horizontal, 28)
                    progress
                        .padding(.top, 22)
                        .padding(.horizontal, 28)
                    transport
                        .padding(.top, 18)
                    secondaryActions
                        .padding(.top, 26)
                        .padding(.horizontal, 28)
                }
                Spacer(minLength: 0)
            }
        }
        .sheet(isPresented: $showQueue) { QueueDrawer() }
    }

    private var background: some View {
        ZStack {
            Color.black
            if let track, !track.image.isEmpty, let url = API.shared.img(track.image, size: "large") {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 60)
                            .opacity(0.55)
                    }
                }
            }
            LinearGradient(
                colors: [.black.opacity(0.25), .black.opacity(0.85)],
                startPoint: .top, endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")

            Spacer()

            Text("Now playing")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.65))

            Spacer()

            Color.clear.frame(width: 38, height: 38)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private func cover(_ track: Track) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.white.opacity(0.08))
            if !track.image.isEmpty, let url = API.shared.img(track.image, size: "large") {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 46))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 46))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
    }

    private func titles(_ track: Track) -> some View {
        VStack(spacing: 6) {
            Text(track.title)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Text(YMNowPlayingText.artistLine(artists: artists(of: track)))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
        }
    }

    private func artists(of track: Track) -> [String] {
        let names = (track.artists ?? []).map(\.name)
        return names.isEmpty ? [track.artist] : names
    }

    private var progress: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule()
                        .fill(.white)
                        .frame(width: YMPlayerLayout.progressWidth(
                            total: player.total, time: player.time, width: geo.size.width))
                }
                .frame(height: 3)
                .frame(maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onEnded { value in
                        guard geo.size.width > 0, player.total > 0 else { return }
                        let fraction = min(1, max(0, value.location.x / geo.size.width))
                        player.seek(fraction * player.total)
                    }
                )
            }
            .frame(height: 12)

            HStack {
                Text(YMPlayerLayout.timeLabel(player.time))
                Spacer()
                Text("-" + YMPlayerLayout.timeLabel(max(0, player.total - player.time)))
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.65))
        }
    }

    private var transport: some View {
        HStack(spacing: 34) {
            Button { player.prev() } label: {
                Image(systemName: "backward.fill").font(.system(size: 22))
            }
            .buttonStyle(.plain)

            Button { player.toggle() } label: {
                Image(systemName: player.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 28))
                    .frame(width: 68, height: 68)
                    .background(.white, in: Circle())
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)

            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 22))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
    }

    private var secondaryActions: some View {
        HStack(spacing: 0) {
            if let track {
                Button {
                    let fav = state.isTrackFavorite(track)
                    Task { await state.setTrackFavorite(track, !fav) }
                } label: {
                    Image(systemName: state.isTrackFavorite(track) ? "heart.fill" : "heart")
                        .font(.system(size: 19))
                        .foregroundStyle(state.isTrackFavorite(track) ? Color.appAccent : .white.opacity(0.85))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }

            Button { showQueue = true } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 19))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
        }
        .padding(.bottom, 8)
    }
}
