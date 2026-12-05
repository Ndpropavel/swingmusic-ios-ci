import SwiftUI

// Страница артиста в стиле Яндекс Музыки: круглый портрет, имя, сводка,
// ряд действий, популярные треки с номерами и сетка альбомов.
struct YMArtistView: View {
    let artist: Artist
    @Environment(AppState.self) var state
    @ObservedObject private var player = AudioPlayer.shared

    @State private var detail: ArtistDetail?
    @State private var loading = true
    @State private var bgImage: UIImage?

    // Для снимков в CI: ImageRenderer не выполняет .task, поэтому данные кладутся снаружи.
    private let injectedDetail: ArtistDetail?

    init(artist: Artist, previewDetail: ArtistDetail? = nil) {
        self.artist = artist
        self.injectedDetail = previewDetail
        _detail = State(initialValue: previewDetail)
        _loading = State(initialValue: previewDetail == nil)
    }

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
        // В снимке (injectedDetail != nil) фон не включаем: onScrollGeometryChange внутри
        // ImageRenderer ломает раскладку и кадр выходит чёрным. На устройстве всё как было.
        .modifier(ConditionalArtistDetailBackground(image: bgImage, color: info.color, enabled: injectedDetail == nil))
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
            // В CI данные уже вложены снаружи — ничего не грузим, чтобы снимок не был пустым.
            guard injectedDetail == nil else { return }
            async let bg: Void = loadBackground(info.image)
            await load()
            await bg
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            // Img берёт картинку из своего кэша: работает и в ImageRenderer.
            ArtistAvatar(artist: info, size: portraitSide)
            .shadow(color: .black.opacity(0.4), radius: 22, y: 8)

            VStack(spacing: 4) {
                Text(info.name)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                let sub = YMArtistSubtitle.text(
                    albumCount: info.albumcount ?? (albums.isEmpty ? nil : albums.count),
                    trackCount: info.trackcount,
                    durationSeconds: info.duration
                )
                if !sub.isEmpty {
                    Text(sub)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            actionRow
                .padding(.top, 2)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private var portraitSide: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 260 : 190
    }

    private var isPlayingThisArtist: Bool {
        player.current.map { $0.artisthash == hash } ?? false
    }

    // Play / пауза одной круглой кнопкой акцента, рядом shuffle и ⋯.
    private var actionRow: some View {
        HStack(spacing: 24) {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                if isPlayingThisArtist {
                    player.toggle()
                } else {
                    state.player.playAll(songs, source: .artist(hash))
                }
            } label: {
                Image(systemName: isPlayingThisArtist ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 56, height: 56)
                    .background(Color.appAccent, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
            .accessibilityLabel(isPlayingThisArtist ? "Pause" : "Play")

            Button {
                state.player.playAll(songs, shuffled: true, source: .artist(hash))
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
            .accessibilityLabel("Shuffle")

            CollectionActionsMenu(tracks: songs)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .frame(maxWidth: .infinity)
    }

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Популярные треки")
                .font(.system(size: 20, weight: .bold))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            ForEach(Array(songs.prefix(10).enumerated()), id: \.element.id) { i, track in
                TrackRow(
                    track: track,
                    num: i + 1,
                    active: state.isCurrentTrack(track),
                    showArt: false
                ) {
                    state.player.play(track, from: songs, source: .artist(hash))
                }
            }
        }
        .environment(\.trackListContext, .artist(hash))
        .padding(.bottom, 24)
    }

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            let page = YMArtistSubtitle.visibleAlbums(albums)

            HStack {
                Text("Альбомы")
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
                let shown = page.shown
                ForEach(Array(shown.enumerated()), id: \.offset) { _, album in
                    NavigationLink(value: album) {
                        VStack(alignment: .leading, spacing: 6) {
                            AlbumCover(album: album, size: 160)
                                .zoomSource("album-\(album.albumhash)")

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


private struct ConditionalArtistDetailBackground: ViewModifier {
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
