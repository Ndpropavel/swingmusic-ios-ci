import SwiftUI

// Страница альбома в стиле Яндекс Музыки: крупная обложка, под ней название и
// исполнитель, ряд действий (круглая фиолетовая Play, shuffle, download, ⋯)
// и нумерованные треки с длительностью.
struct YMAlbumView: View {
    let album: Album
    @Environment(AppState.self) var state
    @ObservedObject private var player = AudioPlayer.shared

    @State private var detail: AlbumDetail?
    @State private var loading = true
    @State private var bgImage: UIImage?

    // Для снимков в CI: ImageRenderer не выполняет .task, поэтому данные кладутся снаружи.
    private let injectedDetail: AlbumDetail?

    init(album: Album, previewDetail: AlbumDetail? = nil) {
        self.album = album
        self.injectedDetail = previewDetail
        _detail = State(initialValue: previewDetail)
        _loading = State(initialValue: previewDetail == nil)
    }

    private var hash: String { album.albumhash }
    private var info: Album { detail?.info ?? album }
    private var tracks: [Track] { detail?.tracks ?? [] }

    // Что качает кнопка download и что предлагает ⋯: весь альбом одной группой.
    private var downloadGroup: DownloadManager.DownloadGroup {
        DownloadManager.DownloadGroup(
            id: "album:\(hash)", kind: .album, name: info.title,
            image: info.image, trackHashes: tracks.map(\.trackhash))
    }

    var body: some View {
        // Плотный фон под всем содержимым: без него ImageRenderer снимает белое на белом,
        // а на устройстве экран остаётся без подложки под списком треков.
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
    }

    private var content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                header
                if loading && tracks.isEmpty {
                    ProgressView()
                        .tint(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else if tracks.isEmpty {
                    Text("Couldn't load this album")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else {
                    trackList
                    footer
                }
                Color.clear.frame(height: 96)
            }
        }
        // В снимке (injectedDetail != nil) фон не включаем: onScrollGeometryChange внутри
        // ImageRenderer ломает раскладку и кадр выходит чёрным. На устройстве всё как было.
        .modifier(ConditionalDetailBackground(image: bgImage, color: info.color, enabled: injectedDetail == nil))
        .navigationTitle(info.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                FavoriteButton(isFavorite: state.isAlbumFavorite(info)) {
                    let a = info
                    Task { await state.setAlbumFavorite(a, !state.isAlbumFavorite(a)) }
                }
            }
        }
        .task {
            // В CI данные уже вложены снаружи — ничего не грузим, чтобы снимок не был пустым.
            guard injectedDetail == nil else { return }
            async let bg: Void = loadBackground(info.image)
            await load()
            await bg
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            // Img берёт картинку из своего кэша: работает и в ImageRenderer,
            // в отличие от AsyncImage, который в рендере не успевает загрузиться.
            Img(url: API.shared.img(info.image), radius: 12)
                .frame(width: coverSide, height: coverSide)
            .shadow(color: .black.opacity(0.45), radius: 24, y: 8)

            VStack(spacing: 4) {
                Text(info.title)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .explicitBadge(tracks.contains { $0.isExplicit })

                Button {
                    let a = info.albumartists?.first
                    state.navigationTarget = .artist(
                        Artist(stub: a?.artisthash ?? info.artisthash,
                               name: a?.name ?? info.artist)
                    )
                } label: {
                    Text(info.artist)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.appAccent)
                }
                .buttonStyle(.plain)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            actionRow
                .padding(.top, 2)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    private var coverSide: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 300 : 240
    }

    private var subtitle: String {
        YMAlbumSubtitle.text(
            trackCount: info.trackcount,
            loadedTracks: tracks.count,
            date: info.date,
            serverDuration: info.duration,
            trackDurations: tracks.map(\.duration)
        )
    }

    // Play / пауза — одна круглая кнопка цвета акцента, как в макете.
    private var isPlayingThisAlbum: Bool {
        player.current?.albumhash == hash
    }

    private var actionRow: some View {
        HStack(spacing: 24) {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                if isPlayingThisAlbum {
                    player.toggle()
                } else {
                    state.player.playAll(ordered, source: .album(hash))
                }
            } label: {
                Image(systemName: isPlayingThisAlbum ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 56, height: 56)
                    .background(Color.appAccent, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(tracks.isEmpty)
            .accessibilityLabel(isPlayingThisAlbum ? "Pause" : "Play")

            Button {
                state.player.playAll(ordered, shuffled: true, source: .album(hash))
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(tracks.isEmpty)
            .accessibilityLabel("Shuffle")

            CollectionDownloadButton(tracks: ordered, group: downloadGroup)
                .disabled(tracks.isEmpty)

            CollectionActionsMenu(tracks: ordered, group: downloadGroup)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .frame(maxWidth: .infinity)
    }

    private var ordered: [Track] {
        tracks.sorted { a, b in
            let da = a.disc ?? 1, db = b.disc ?? 1
            if da != db { return da < db }
            return (a.trackno ?? 0) < (b.trackno ?? 0)
        }
    }

    private var trackList: some View {
        VStack(spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { i, track in
                TrackRow(
                    track: track,
                    num: i + 1,
                    active: state.isCurrentTrack(track),
                    showArt: false
                ) {
                    state.player.play(track, from: ordered, source: .album(hash))
                }
            }
        }
        .environment(\.trackListContext, .album(hash))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let d = detail?.info.date {
                Text(Date(timeIntervalSince1970: TimeInterval(d))
                    .formatted(date: .long, time: .omitted))
            }
            if let copyright = detail?.info.copyright, !copyright.isEmpty {
                Text(copyright)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    private func load() async {
        if let d = try? await API.shared.album(hash) {
            detail = d
        } else {
            // Оффлайн: собираем альбом из скачанных треков.
            let downloaded = DownloadManager.shared.downloadedTracks.filter { $0.albumhash == hash }
            if !downloaded.isEmpty {
                detail = AlbumDetail(info: album, tracks: downloaded)
            }
        }
        loading = false
    }

    private func loadBackground(_ image: String) async {
        guard !image.isEmpty, let url = API.shared.img(image) else { return }
        var req = URLRequest(url: url)
        if let tk = API.shared.token {
            req.setValue("Bearer \(tk)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, _) = try? await Net.session.data(for: req),
              let img = UIImage(data: data) else { return }
        bgImage = img
    }
}

// Кнопка download в ряду действий: стрелка вниз, пока альбом не скачан,
// зелёная галочка — когда скачан, кольцо с прогрессом — пока качается.
// Состояние считается по группе, поэтому переживает уход с экрана.
struct CollectionDownloadButton: View {
    let tracks: [Track]
    let group: DownloadManager.DownloadGroup
    var size: CGFloat = 44
    @ObservedObject private var dm = DownloadManager.shared

    private var savedHashes: [String] {
        dm.downloadGroups.first { $0.id == group.id }?.trackHashes ?? group.trackHashes
    }

    private var allDone: Bool {
        !savedHashes.isEmpty && savedHashes.allSatisfy { dm.downloads[$0] == .completed }
    }

    private var isActive: Bool {
        group.trackHashes.contains { hash in
            switch dm.downloads[hash] {
            case .downloading, .queued: return true
            default: return false
            }
        }
    }

    private var progress: Double {
        let hashes = savedHashes
        guard !hashes.isEmpty else { return 0 }
        let done = hashes.reduce(0.0) { acc, hash in
            switch dm.downloads[hash] {
            case .completed: acc + 1
            case .downloading(let p): acc + p
            default: acc
            }
        }
        return min(1, done / Double(hashes.count))
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if allDone {
                dm.removeGroup(dm.downloadGroups.first { $0.id == group.id } ?? group)
            } else if !isActive {
                dm.downloadAll(tracks, group: group)
            }
        } label: {
            ZStack {
                Image(systemName: allDone ? "checkmark.circle.fill" : "arrow.down.circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(allDone ? Color.green : Color.primary)
                    .contentTransition(.symbolEffect(.replace))

                if isActive {
                    Circle()
                        .trim(from: 0, to: max(0.04, progress))
                        .stroke(Color.appAccent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(7)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(allDone ? "Remove download" : isActive ? "Downloading" : "Download")
    }
}


// Обёртка, чтобы включать/выключать фон без ветвления в body.
private struct ConditionalDetailBackground: ViewModifier {
    let image: UIImage?
    let color: String?
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.detailBackground(image, color: color)
        } else {
            content.background(Color.black.ignoresSafeArea())
        }
    }
}
