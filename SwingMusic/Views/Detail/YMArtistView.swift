import SwiftUI

// Страница артиста в стиле Яндекс Музыки: круглый портрет, имя, сводка,
// кнопки воспроизведения, популярные треки и сетка альбомов.
struct YMArtistView: View {
    let artist: Artist
    @Environment(AppState.self) var state

    @State private var detail: ArtistDetail?
    @State private var loading = true
    @State private var bgImage: UIImage?

    private var hash: String { artist.artisthash }
    private var info: Artist { detail?.artist ?? artist }
    private var songs: [Track] { detail?.tracks ?? [] }
    private var albums: [Album] { detail?.albumSections.flatMap(\.albums) ?? [] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
    }

    private var content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                header
                if loading && songs.isEmpty && albums.isEmpty {
                    ProgressView()
                        .tint(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else if songs.isEmpty && albums.isEmpty {
                    Text("Couldn't load this artist")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else {
                    if !songs.isEmpty { popularSection }
                    if !albums.isEmpty { albumsSection }
                }
                Color.clear.frame(height: 96)
            }
        }
        .detailBackground(bgImage, color: info.color)
        .navigationTitle(info.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                FavoriteButton(isFavorite: state.isArtistFavorite(info)) {
                    let a = info
                    Task { await state.setArtistFavorite(a, !state.isArtistFavorite(a)) }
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
                Circle().fill(.primary.opacity(0.08))
                if let url = API.shared.artistImg(info.image) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Image(systemName: "music.mic")
                                .font(.system(size: 40))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(Circle())
                } else {
                    Image(systemName: "music.mic")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: portraitSide, height: portraitSide)
            .shadow(color: .black.opacity(0.4), radius: 22, y: 8)

            VStack(spacing: 4) {
                Text(info.name)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                let sub = YMArtistSubtitle.text(
                    albumCount: info.albumcount,
                    trackCount: info.trackcount,
                    durationSeconds: info.duration
                )
                if !sub.isEmpty {
                    Text(sub)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            playButtons
                .disabled(songs.isEmpty)
                .padding(.top, 2)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private var portraitSide: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 260 : 190
    }

    private var playButtons: some View {
        HStack(spacing: 12) {
            Button {
                state.player.playAll(songs, source: .none)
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
                state.player.playAll(songs, shuffled: true, source: .none)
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

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Popular")
                .font(.system(size: 20, weight: .bold))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            ForEach(Array(songs.prefix(10).enumerated()), id: \.element.id) { i, track in
                TrackRow(
                    track: track,
                    num: i + 1,
                    active: state.isCurrentTrack(track)
                ) {
                    state.player.play(track, from: songs, source: .none)
                }
            }
        }
        .padding(.bottom, 24)
    }

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            let page = YMArtistSubtitle.visibleAlbums(albums)

            HStack {
                Text("Albums")
                    .font(.system(size: 20, weight: .bold))
                Spacer()
                if page.hasMore {
                    Text("\(albums.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 140), spacing: 14)],
                spacing: 18
            ) {
                ForEach(page.shown, id: \.id) { album in
                    NavigationLink(value: album) {
                        VStack(alignment: .leading, spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(.primary.opacity(0.08))
                                if let url = API.shared.img(album.image) {
                                    AsyncImage(url: url) { phase in
                                        if let image = phase.image {
                                            image.resizable().scaledToFill()
                                        } else {
                                            Image(systemName: "square.stack")
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                            .aspectRatio(1, contentMode: .fit)

                            Text(album.title)
                                .font(.footnote.weight(.medium))
                                .lineLimit(1)

                            if let year = album.date {
                                Text(Date(timeIntervalSince1970: TimeInterval(year))
                                    .formatted(.dateTime.year()))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 24)
    }

    private func load() async {
        if let d = try? await API.shared.artist(hash) {
            detail = d
        }
        loading = false
    }

    private func loadBackground(_ image: String) async {
        guard !image.isEmpty, let url = API.shared.artistImg(image) else { return }
        var req = URLRequest(url: url)
        if let tk = API.shared.token {
            req.setValue("Bearer \(tk)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, _) = try? await Net.session.data(for: req),
              let img = UIImage(data: data) else { return }
        bgImage = img
    }
}
