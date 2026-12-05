import SwiftUI

struct HomeView: View {
    @Environment(AppState.self) var state
    @State private var showSettings = false
    @State private var heroes: [HeroPick] = []
    @Namespace private var zoomNS

    private struct HeroPick: Identifiable {
        let album: Album
        let label: String
        var id: String { album.albumhash }
    }

    private enum HomeRoute: Hashable {
        case allAlbums, allArtists, favoriteSongs
    }

    @State private var didLoad = false

    private var isLoading: Bool { !didLoad && state.homeSections.isEmpty }

    // Есть ли что показать в блоке выше секций сервера: баннер «Плейлист дня» и «Тренды».
    // Если ни обложек, ни треков нет (новый сервер, офлайн) — блок не занимает место.
    private var hasBanner: Bool { !heroes.isEmpty || !state.topTracks.isEmpty }

    var body: some View {
        @Bindable var state = state
        NavigationStack(path: $state.homePath) {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if isLoading {
                        skeleton
                    } else {
                        // Своё содержимое рисуем сразу, не дожидаясь секций сервера: их загрузка
                        // раньше прятала весь экран под скелетоном.
                        banner
                        if !state.recentPlayed.isEmpty {
                            recentSection
                        }
                        if !state.topTracks.isEmpty {
                            trendsSection
                        }

                        ForEach(state.homeSections) { serverSection($0) }

                        if state.homeSections.isEmpty && !hasBanner && state.recentPlayed.isEmpty {
                            emptyState
                        }
                    }
                    Color.clear.frame(height: 190)
                }
                .padding(.top, 8)
            }
            .squeezeMiniPlayer(state)
            .background { AmbientBackground() }
            // Заголовок «Главная» — самый крупный текст экрана; тулбарная кнопка аватара — справа.
            .navigationTitle("Главная")
            .refreshable {
                async let sections: Void = state.loadHomeSections()
                async let feed: Void = state.loadHome()
                _ = await (sections, feed)
                heroes = pickHeroes()
            }
            .toolbar {
                // Аватар ведёт в настройки — как и раньше; сюда же уезжают поиск и фильтр, чтобы
                // правый край тулбара оставался за ним.
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        avatar
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Профиль и настройки")
                    .padding(.trailing, 4)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { state.tab = .search } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Поиск")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Фильтры")
                }
            }
            .navigationDestination(isPresented: $showSettings) {
                SettingsView()
            }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .allAlbums: AlbumsGridView()
                case .allArtists: ArtistsGridView()
                case .favoriteSongs: FavoriteTracksView()
                }
            }
            .appDestinations(zoom: zoomNS)
        }
        .environment(\.zoomNamespace, zoomNS)
        .task {
            // Секции сервера — первыми: на пустом экране это единственный контент.
            await state.loadHomeSections()
            didLoad = true
            // Показываем, что есть, а уже загруженное не перезапрашиваем.
            heroes = pickHeroes()
            if state.recentPlayed.isEmpty || state.topTracks.isEmpty {
                await state.loadHome()
                heroes = pickHeroes()
            }
        }
    }

    private func playAlbum(_ album: Album, shuffled: Bool = false) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            guard let tracks = try? await API.shared.albumTracks(album.albumhash),
                  !tracks.isEmpty else { return }
            state.player.playAll(tracks, shuffled: shuffled)
        }
    }

    private func playTrack(_ track: Track, from queue: [Track]) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        state.player.play(track, from: queue)
    }

    // Аватар в тулбаре: фото последнего прослушанного альбома, иначе иконка профиля.
    private var avatar: some View {
        ZStack {
            if let url = state.recentPlayed.first.flatMap({ API.shared.img($0.image, size: "small") }) {
                Img(url: url, radius: 18)
            } else {
                Circle().fill(Color(.tertiarySystemFill))
            }
            Circle()
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        }
        .frame(width: 36, height: 36)
        .overlay(alignment: .bottomTrailing) {
            if state.recentPlayed.isEmpty {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.primary)
            }
        }
    }

    // MARK: - Баннер «Плейлист дня»

    @ViewBuilder
    private var banner: some View {
        if let pick = heroes.first {
            dailyPlaylistBanner(pick)
                .padding(.horizontal, 16)
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        playAlbum(pick.album)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 56, height: 56)
                            .background(Color.white, in: Circle())
                            .shadow(color: Color.appAccent.opacity(0.45), radius: 14, y: 6)
                    }
                    .buttonStyle(PressableCardStyle())
                    .padding(.trailing, 28)
                    .padding(.bottom, 24)
                    .accessibilityLabel("Слушать \(pick.album.title)")
                }
        }
    }

    private func dailyPlaylistBanner(_ pick: HeroPick) -> some View {
        NavigationLink(value: pick.album) {
            ZStack(alignment: .bottomLeading) {
                // Фон макета — фиолетовый градиент. Обложка героя уходит в него справа,
                // растушёвкой, а не вторым каркасом поверх.
                LinearGradient(
                    colors: [
                        Color(red: 0.62, green: 0.34, blue: 1.00),
                        Color(red: 0.42, green: 0.18, blue: 0.86),
                        Color(red: 0.22, green: 0.08, blue: 0.48)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let url = API.shared.img(pick.album.image, size: "") {
                    Img(url: url, radius: 0)
                        .frame(width: 230, height: 230)
                        .saturation(1.1)
                        .opacity(0.9)
                        .mask {
                            // Держим верхнюю и правую кромки мягкими, чтобы обложка тонула в градиенте.
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .white, location: 0.55)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        }
                        .blendMode(.plusLighter)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .offset(x: 40, y: 24)
                }

                // Затемнение под текстом, чтобы белое читалось и с обложки.
                LinearGradient(
                    colors: [.clear, .black.opacity(0.18)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("ПЛЕЙЛИСТ ДНЯ")
                        .font(.system(size: 11, weight: .heavy))
                        .kerning(1.4)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(pick.album.title)
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(pick.album.artist) · \(pick.label)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .padding(.trailing, 72)
            }
            .frame(height: 196)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: Color.appAccent.opacity(0.35), radius: 18, y: 10)
        }
        .buttonStyle(PressableCardStyle())
        .contextMenu { AlbumMenuItems(album: pick.album) }
    }

    // MARK: - «Недавно прослушанные»

    private var recentSection: some View {
        section("Недавно прослушанные", seeAll: .allAlbums) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(Array(state.recentPlayed.prefix(12))) { a in
                        NavigationLink(value: a) {
                            VStack(alignment: .leading, spacing: 8) {
                                Img(url: API.shared.img(a.image), radius: 18, blurhash: a.blurhash, placeholderColor: a.color)
                                    .frame(width: 132, height: 132)
                                    .shadow(color: .black.opacity(0.45), radius: 10, y: 5)
                                    .zoomSource("album-\(a.albumhash)")
                                Text(a.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(a.artist)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 132, alignment: .leading)
                        }
                        .buttonStyle(PressableCardStyle())
                        .contextMenu { AlbumMenuItems(album: a) }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollClipDisabled()
        }
    }

    // MARK: - «Тренды»

    private var trendsSection: some View {
        let tracks = Array(state.topTracks.prefix(5))
        return section("Тренды", subtitle: "Слушают на этой неделе", seeAll: .favoriteSongs) {
            VStack(spacing: 0) {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                    trendRow(rank: i + 1, track: t, queue: state.topTracks)
                    if i < tracks.count - 1 {
                        Divider().padding(.leading, 106)
                    }
                }
            }
            .padding(.vertical, 4)
            .nativeCard(22)
            .padding(.horizontal, 16)
        }
    }

    private func trendRow(rank: Int, track: Track, queue: [Track]) -> some View {
        let active = state.isCurrentTrack(track)
        return Button {
            playTrack(track, from: queue)
        } label: {
            HStack(spacing: 14) {
                Text("\(rank)")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(active ? AnyShapeStyle(Color.appAccent) : AnyShapeStyle(.tertiary))
                    .frame(width: 20, alignment: .center)

                ZStack {
                    Img(url: API.shared.img(track.image), radius: 12, blurhash: track.blurhash, placeholderColor: track.color)
                        .frame(width: 54, height: 54)
                    if active {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.black.opacity(0.5))
                            .frame(width: 54, height: 54)
                        NowPlayingIndicator(color: .white)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.system(size: 15, weight: active ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .explicitBadge(track.isExplicit)
                    Text(track.artist)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: active ? "waveform" : "ellipsis")
                    .font(.system(size: active ? 17 : 16, weight: .semibold))
                    .foregroundStyle(active ? AnyShapeStyle(Color.appAccent) : AnyShapeStyle(.tertiary))
                    .frame(width: 22)
                    .symbolEffect(.variableColor.iterative, isActive: active)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { trackMenuItems(track) }
        .accessibilityLabel("Слушать \(track.title), \(track.artist), номер \(rank)")
    }

    // MARK: - Секции сервера

    @ViewBuilder
    private func trackMenuItems(_ track: Track) -> some View {
        Button {
            AudioPlayer.shared.addLast(track)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } label: { Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward") }
        Button { state.requestedTrackForPlaylist = track } label: { Label("Add to Playlist", systemImage: "text.badge.plus") }
    }

    @ViewBuilder
    private func serverSection(_ s: HomeSection) -> some View {
        section(s.title, subtitle: s.description) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(s.items.enumerated()), id: \.offset) { _, item in
                        homeItemCard(item)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 16, for: .scrollContent)
        }
    }

    @ViewBuilder
    private func homeItemCard(_ item: HomeItem) -> some View {
        switch item {
        case .album(let a):
            NavigationLink(value: a) { AlbumCard(album: a, size: 150) }
                .buttonStyle(PressableCardStyle())
        case .artist(let a):
            NavigationLink(value: a) {
                VStack(spacing: 8) {
                    ArtistAvatar(artist: a, size: 150)
                    VStack(spacing: 2) {
                        Text(a.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary).lineLimit(1)
                        Text("Artist").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    .frame(width: 150)
                }
            }
            .buttonStyle(PressableCardStyle())
        case .playlist(let pl):
            NavigationLink(value: pl) {
                VStack(alignment: .leading, spacing: 10) {
                    PlaylistImageGrid(playlist: pl, size: 150)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pl.name).font(.system(size: 15, weight: .bold)).foregroundStyle(.primary).lineLimit(1)
                        Text("\(pl.trackcount) songs").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 150)
            }
            .buttonStyle(PressableCardStyle())
        case .track(let t):
            Button { playTrack(t, from: [t]) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    AlbumArt(track: t, size: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary).lineLimit(1)
                            .explicitBadge(t.isExplicit)
                        Text(t.artist).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(width: 150, alignment: .leading)
                }
            }
            .buttonStyle(PressableCardStyle())
            .contextMenu { trackMenuItems(t) }
        case .favorites(let f):
            NavigationLink(value: HomeRoute.favoriteSongs) {
                VStack(alignment: .leading, spacing: 8) {
                    FavoritesArtwork(image: f.image)
                        .frame(width: 150, height: 150)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Favorite Songs").font(.system(size: 15, weight: .bold)).foregroundStyle(.primary).lineLimit(1)
                        Text("Playlist").font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(width: 150, alignment: .leading)
                }
            }
            .buttonStyle(PressableCardStyle())
        case .mix(let m):
            NavigationLink(value: m) {
                VStack(alignment: .leading, spacing: 8) {
                    MixArtwork(mix: m, cornerRadius: 12)
                        .frame(width: 150, height: 150)
                        .zoomSource("mix-\(m.id)")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.tagline?.isEmpty == false ? m.tagline! : m.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        // Only recently played mixes carry a play time; the type label takes its place there.
                        if let time = m.time, !time.isEmpty {
                            Text(m.typeLabel).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(width: 150, alignment: .leading)
                }
            }
            .buttonStyle(PressableCardStyle())
        }
    }

    // MARK: - Заглушки

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.house")
                .font(.system(size: 38))
                .foregroundStyle(.secondary)
            Text("Nothing here yet")
                .font(.system(size: 17, weight: .semibold))
            Text("Pull to refresh once your server has some listening data.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            if !DownloadManager.shared.downloadedHashes.isEmpty {
                Button {
                    state.tab = .library
                    state.libraryPath.append(LibItem.downloads)
                } label: {
                    Label("Go to Downloads", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .padding(.horizontal, 20).frame(height: 46)
                        .background(Color.primary, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 460)
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 28) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(.secondarySystemBackground))
                .frame(height: 196)
                .padding(.horizontal, 16)
            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 14) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(.secondarySystemBackground))
                        .frame(width: 170, height: 22)
                        .padding(.horizontal, 16)
                    HStack(spacing: 16) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color(.secondarySystemBackground))
                                .frame(width: 132, height: 132)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .redacted(reason: .placeholder)
    }

    // MARK: - Баннер дня

    // Выбор обложки для баннера идёт от того, что пользователь слушал недавно; при молчании
    // сервера — от свежих альбомов, чтобы баннер не был пустым.
    private func pickHeroes() -> [HeroPick] {
        var picks: [HeroPick] = []
        var used = Set<String>()
        func add(_ album: Album?, _ label: String) {
            guard let album, !used.contains(album.albumhash) else { return }
            used.insert(album.albumhash)
            picks.append(HeroPick(album: album, label: label))
        }

        add(state.recentPlayed.first, "Потому что вы его слушали")
        add(state.recentAdded.first, "Новое в медиатеке")
        add(state.recentPlayed.dropFirst().randomElement(), "Вернуться к знакомому")
        add(state.recentAdded.dropFirst().randomElement(), "Из вашей медиатеки")
        return Array(picks.prefix(4))
    }

    private func section<C: View>(
        _ title: String,
        subtitle: String? = nil,
        seeAll: HomeRoute? = nil,
        @ViewBuilder content: () -> C
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                if let seeAll {
                    NavigationLink(value: seeAll) {
                        sectionHeader(title, subtitle: subtitle, chevron: true)
                    }
                    .buttonStyle(.plain)
                } else {
                    sectionHeader(title, subtitle: subtitle, chevron: false)
                }
            }
            .padding(.horizontal, 16)
            content()
        }
    }

    private func sectionHeader(_ title: String, subtitle: String?, chevron: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.primary)
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// The favorites card's cover: the last favorited song's artwork, blurred, under a heart.
private struct FavoritesArtwork: View {
    let image: String?

    var body: some View {
        ZStack {
            if let image, let url = API.shared.img(image, size: "small") {
                Img(url: url, radius: 0)
                    .blur(radius: 18, opaque: true)
                    .overlay(Color.black.opacity(0.25))
            } else {
                Color.primary.opacity(0.08)
            }
            Image(systemName: "heart.fill")
                .font(.system(size: 52, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
