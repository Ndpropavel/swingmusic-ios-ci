import SwiftUI
import Network

// Полноэкранный «Сейчас играет» под макет nloverx Music: размытый фон из обложки,
// шапка «вниз + ώ⋯», крупная обложка со скруглениями, название с исполнителем
// и фиолетовым сердцем, таймкоды «1:42 / 3:52», ряд shuffle–prev–пауза–next–repeat,
// снизу пилюля устройства и иконка очереди.
struct YMNowPlayingView: View {
    @Environment(AppState.self) var state
    @Environment(\.dismiss) private var dismiss
    @State private var showQueue = false
    // Пилюля: следим за сетью, чтобы честно различить «iPhone» и «This iPhone».
    @State private var isOnCellular = false

    // Наложенные поверх плеера значения и действия (снимки в CI). Живой экран их не задаёт.
    var overrides: YMNowPlayingOverrides?
    // Трек-образец для снимков: без него экран показывает то, что играет.
    var previewTrack: Track?

    private var player: AudioPlayer { state.player }
    private var track: Track? { previewTrack ?? player.current }
    private var accent: Color { Color.appAccent }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                if let track {
                    cover(track)
                        .padding(.horizontal, 32)
                    titles(track)
                        .padding(.top, 24)
                        .padding(.horizontal, 28)
                    progress
                        .padding(.top, 18)
                        .padding(.horizontal, 28)
                    transport
                        .padding(.top, 16)
                        .padding(.horizontal, 28)
                }
                Spacer(minLength: 0)
                bottomBar
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
            }
        }
        .sheet(isPresented: $showQueue) { QueueDrawer() }
        .task(id: track?.trackhash) { await refreshCellular() }
    }

    // Значения с наложением: у снимка — свои, у живого экрана — из плеера.
    private var shownPlaying: Bool { overrides?.isPlaying ?? player.playing }
    private var shownTime: Double { overrides?.time ?? player.time }
    private var shownTotal: Double { overrides?.total ?? player.total }
    private var shownShuffle: Bool { overrides?.shuffle ?? player.shuffle }
    private var shownFavorite: Bool { overrides?.favorite ?? (track.map(state.isTrackFavorite) ?? false) }
    private var shownRepeatIcon: String { overrides?.repeatIcon ?? repeatIcon(player.loop) }
    private var shownRepeatLabel: String { overrides?.repeatLabel ?? repeatLabel(player.loop) }
    private var shownRepeatOn: Bool { overrides?.repeatOn ?? (player.loop != .off) }

    private func repeatIcon(_ loop: AudioPlayer.LoopMode) -> String {
        switch loop {
        case .one: "repeat.1"
        case .all, .off: "repeat"
        }
    }

    private func repeatLabel(_ loop: AudioPlayer.LoopMode) -> String {
        switch loop {
        case .off: "Repeat off"
        case .all: "Repeat all"
        case .one: "Repeat one"
        }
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

    // Шапка: слева «вниз», по центру название ώ⋯ с плюсом, справа пусто для баланса.
    private var header: some View {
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

            HStack(spacing: 8) {
                Text("ώ⋯")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)

                // Плюс в названии: поставить текущий трек следом в очереди.
                if let track {
                    Button { player.addNext(track) } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 20, height: 20)
                            .background(.white, in: Circle())
                            .overlay(Circle().stroke(.black.opacity(0.08), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Play next")
                }
            }

            Spacer()

            Color.clear.frame(width: 38, height: 38)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private func cover(_ track: Track) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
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
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 46))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
    }

    // Название и исполнитель слева, фиолетовое сердце-лайк справа.
    private func titles(_ track: Track) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(track.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Text(YMNowPlayingText.artistLine(artists: artists(of: track)))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                let fav = state.isTrackFavorite(track)
                Task { await state.setTrackFavorite(track, !fav) }
            } label: {
                Image(systemName: shownFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 24))
                    .foregroundStyle(shownFavorite ? accent : .white.opacity(0.85))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shownFavorite ? "Unlike" : "Like")
        }
    }

    private func artists(of track: Track) -> [String] {
        let names = (track.artists ?? []).map(\.name)
        return names.isEmpty ? [track.artist] : names
    }

    private var progress: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule()
                        .fill(.white)
                        .frame(width: geo.size.width * YMNowPlayingLayout.progressFraction(
                            total: shownTotal, time: shownTime))
                }
                .frame(height: 4)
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
            .frame(height: 14)

            HStack {
                Text(YMPlayerLayout.timeLabel(shownTime))
                Spacer()
                Text("/ " + YMPlayerLayout.timeLabel(max(0, shownTotal)))
            }
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.75))
        }
    }

    // Ряд управления: shuffle, prev, большая белая пауза, next, repeat.
    private var transport: some View {
        HStack(spacing: 0) {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(shownShuffle ? accent : .white.opacity(0.85))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shownShuffle ? "Shuffle on" : "Shuffle off")

            Spacer(minLength: 12)

            Button { player.prev() } label: {
                Image(systemName: "backward.fill").font(.system(size: 24))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Previous"))

            Spacer(minLength: 12)

            Button { player.toggle() } label: {
                Image(systemName: shownPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30))
                    .frame(width: 72, height: 72)
                    .background(.white, in: Circle())
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shownPlaying ? Text("Pause") : Text("Play"))

            Spacer(minLength: 12)

            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 24))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Next"))

            Spacer(minLength: 12)

            Button { player.cycleLoop() } label: {
                Image(systemName: shownRepeatIcon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(shownRepeatOn ? accent : .white.opacity(0.85))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shownRepeatLabel)
        }
        .foregroundStyle(.white)
    }

    // Пилюля устройства и иконка очереди — у нижней кромки.
    private var bottomBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6, height: 6)
                Image(systemName: "iphone")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Text(YMNowPlayingLayout.deviceName(isCellular: isOnCellular))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.white.opacity(0.12), in: Capsule())
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

            Button { showQueue = true } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Queue")
        }
    }

    // Лучший доступный сигнал «в устройстве есть SIM»: Wi-Fi-интерфейс значит не сотовая передача.
    private func refreshCellular() async {
        let path = NWPathMonitor().currentPath
        let iface = path.availableInterfaces.first
        isOnCellular = iface?.type == .cellular
    }
}

// Наложенные значения для снимков: ImageRenderer не умеет в живой AVPlayer,
// поэтому CI рисует экран с подставленными временем, режимами и лайком.
struct YMNowPlayingOverrides {
    var isPlaying = false
    var time: Double = 0
    var total: Double = 0
    var favorite = false
    var shuffle = false
    var repeatIcon = "repeat"
    var repeatLabel = "Repeat off"
    var repeatOn = false
}
