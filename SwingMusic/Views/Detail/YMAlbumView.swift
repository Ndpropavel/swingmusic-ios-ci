import SwiftUI

// Страница альбома в стиле Яндекс Музыки: крупная обложка, под ней название и
// исполнитель, цветной фон из обложки, строки треков без номеров-кружков.
struct YMAlbumView: View {
    let album: Album
    @Environment(AppState.self) var state

    @State private var detail: AlbumDetail?
    @State private var loading = true
    @State private var bgImage: UIImage?

    private var hash: String { album.albumhash }
    private var info: Album { detail?.info ?? album }
    private var tracks: [Track] { detail?.tracks ?? [] }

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
        .detailBackground(bgImage, color: info.color)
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
            async let bg: Void = loadBackground(info.image)
            await load()
            await bg
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.primary.opacity(0.08))
                if let url = API.shared.img(info.image) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Image(systemName: "square.stack")
                                .font(.system(size: 40))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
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

            playButtons
                .disabled(tracks.isEmpty)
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

    private var playButtons: some View {
        HStack(spacing: 12) {
            Button {
                state.player.playAll(ordered, source: .album(hash))
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color.appAccent, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            Button {
                state.player.playAll(ordered, shuffled: true, source: .album(hash))
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.primary.opacity(0.08), in: Circle())
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
        }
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
            ForEach(Array(ordered.enumerated()), id: \.element.id) { _, track in
                TrackRow(
                    track: track,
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
