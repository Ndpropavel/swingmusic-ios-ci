import SwiftUI

// Медиатека, как в макете: заголовок, «+ Создать плейлист», вкладки
// «Плейлисты | Альбомы | Исполнители» с фиолетовым подчёркиванием
// и содержимое выбранной вкладки под ними.
struct LibraryView: View {
    @Environment(AppState.self) var state
    @State private var showingCreateAlert = false
    @State private var newPlaylistName = ""
    @State private var showSettings = false
    @State private var tab: LibTab = .playlists
    @Namespace private var zoomNS

    private var menu: [LibItem] { [.folders, .artists, .albums, .playlists, .downloads] }

    var body: some View {
        @Bindable var state = state
        NavigationStack(path: $state.libraryPath) {
            VStack(spacing: 0) {
                libHeader
                LibTabBar(selection: $tab, ns: zoomNS)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        switch tab {
                        case .playlists: playlistsPane
                        case .albums: albumsPane
                        case .artists: artistsPane
                        }
                        Color.clear.frame(height: 100)
                    }
                }
                .refreshable {
                    await state.loadAlbums()
                    await state.loadArtists()
                    await state.loadPlaylists()
                    await state.loadHome()
                }
            }
            .squeezeMiniPlayer(state)
            .background { AmbientBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 22))
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settings")
                }
            }
            .alert("Новый плейлист", isPresented: $showingCreateAlert) {
                TextField("Название плейлиста", text: $newPlaylistName)
                Button("Отмена", role: .cancel) { newPlaylistName = "" }
                Button("Создать") {
                    let name = newPlaylistName
                    newPlaylistName = ""
                    Task {
                        _ = try? await API.shared.createPlaylist(name)
                        await state.loadPlaylists()
                    }
                }
            } message: {
                Text("Введите название нового плейлиста.")
            }
            .navigationDestination(isPresented: $showSettings) {
                SettingsView()
            }
            .navigationDestination(for: LibItem.self) { item in
                switch item {
                case .folders: FolderBrowserView()
                case .favoriteArtists: ArtistsGridView()
                case .artists: ArtistsGridView()
                case .favoriteAlbums: AlbumsGridView()
                case .albums: AlbumsGridView()
                case .playlists: PlaylistsListView()
                case .newestAlbums: RecentlyAddedView()
                case .recentlyPlayed: AlbumsGridView()
                case .songs: FavoriteTracksView()
                case .favoriteSongs: FavoriteTracksView()
                case .downloads: DownloadsView()
                case .dropbox: DropboxView()
                }
            }
            .appDestinations(zoom: zoomNS)
        }
        .environment(\.zoomNamespace, zoomNS)
        .task {
            await state.loadAlbums()
            await state.loadArtists()
            await state.loadPlaylists()
            if state.recentAdded.isEmpty { await state.loadHome() }
        }
    }

    // MARK: Заголовок

    private var libHeader: some View {
        HStack(alignment: .center) {
            Text("Медиатека")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.primary)
            Spacer()
            Button {
                showingCreateAlert = true
            } label: {
                Label("Создать плейлист", systemImage: "plus")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.appAccent)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .overlay {
                        Capsule().strokeBorder(Color.appAccent.opacity(0.7), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Создать плейлист")
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    // MARK: Вкладка «Плейлисты»

    private var playlistsPane: some View {
        VStack(spacing: 0) {
            // Быстрый доступ: перемешать всю медиатеку.
            Button {
                Task { await state.shuffleLibrary() }
            } label: {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.appAccent.gradient)
                        .frame(width: 52, height: 52)
                        .overlay {
                            Image(systemName: "shuffle")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Перемешать медиатеку")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.primary)
                        Text("Вся музыка в случайном порядке")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if state.shufflingLibrary { ProgressView().tint(Color.appAccent) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(state.shufflingLibrary)

            NavigationLink(value: LibItem.downloads) {
                folderLink(icon: "arrow.down.circle.fill", tint: .green, title: "Загрузки")
            }
            .buttonStyle(.plain)

            NavigationLink(value: LibItem.folders) {
                folderLink(icon: "folder.fill", tint: Color.appAccent, title: "Папки")
            }
            .buttonStyle(.plain)

            if state.allPlaylists.isEmpty {
                Text("Плейлистов пока нет")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
            } else {
                let others = state.allPlaylists.filter { !$0.pinned }
                let pinned = state.allPlaylists.filter { $0.pinned }
                if !others.isEmpty {
                    sectionTitle(pinned.isEmpty ? "Плейлисты" : "Все плейлисты", count: others.count)
                    ForEach(others) { playlistRow($0) }
                }
                if !pinned.isEmpty {
                    sectionTitle("Закреплённые", count: pinned.count)
                    ForEach(pinned) { playlistRow($0) }
                }
            }
        }
    }

    private func folderLink(icon: String, tint: Color, title: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.gradient)
                .frame(width: 52, height: 52)
                .overlay {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                }
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func sectionTitle(_ text: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)
            Text("\(count)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 8)
    }

    // Строка плейлиста: обложка, название, число треков, закрепление.
    @ViewBuilder
    private func playlistRow(_ pl: Playlist) -> some View {
        NavigationLink(value: pl) {
            HStack(spacing: 12) {
                PlaylistImageGrid(playlist: pl, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pl.name)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(LibCount.songs(pl.trackcount))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if pl.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(45))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Вкладка «Альбомы»

    private var albumsPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Альбомы")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text("\(state.allAlbums.count)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                NavigationLink(value: LibItem.albums) {
                    Text("Все")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.appAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            let items = Array(state.allAlbums.prefix(24))
            if items.isEmpty {
                panePlaceholder("Альбомы не загрузились")
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150), spacing: 14)],
                    spacing: 18
                ) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, album in
                        NavigationLink(value: album) {
                            AlbumCard(album: album, size: 150)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: Вкладка «Исполнители»

    private var artistsPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Исполнители")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.primary)
                Text("\(state.allArtists.count)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                NavigationLink(value: LibItem.artists) {
                    Text("Все")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.appAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            let items = Array(state.allArtists.prefix(24))
            if items.isEmpty {
                panePlaceholder("Исполнители не загрузились")
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 110), spacing: 14)],
                    spacing: 18
                ) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, artist in
                        NavigationLink(value: artist) {
                            ArtistCard(artist: artist, size: 110)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func panePlaceholder(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 36)
    }
}

// Вкладки медиатеки и число треков в подписи — вынесено, чтобы проверялось тестами.
enum LibTab: String, CaseIterable, Identifiable {
    case playlists, albums, artists

    var id: String { rawValue }

    var title: String {
        switch self {
        case .playlists: "Плейлисты"
        case .albums: "Альбомы"
        case .artists: "Исполнители"
        }
    }
}

enum LibCount {
    static func songs(_ count: Int) -> String {
        "\(count) " + plural(count, one: "трек", few: "трека", many: "треков")
    }

    static func plural(_ n: Int, one: String, few: String, many: String) -> String {
        let mod100 = abs(n) % 100
        let mod10 = abs(n) % 10
        if mod100 >= 11 && mod100 <= 14 { return many }
        switch mod10 {
        case 1: return one
        case 2, 3, 4: return few
        default: return many
        }
    }
}

// «Плейлисты | Альбомы | Исполнители» с фиолетовым подчёркиванием под выбранной.
struct LibTabBar: View {
    @Binding var selection: LibTab
    var ns: Namespace.ID

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(LibTab.allCases) { item in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            selection = item
                        }
                    } label: {
                        VStack(spacing: 8) {
                            Text(item.title)
                                .font(.system(size: 15, weight: selection == item ? .semibold : .medium))
                                .foregroundStyle(selection == item ? Color.primary : Color.secondary)
                            ZStack {
                                Color.clear.frame(height: 3)
                                if selection == item {
                                    Capsule()
                                        .fill(Color.appAccent)
                                        .matchedGeometryEffect(id: "libTabUnderline", in: ns)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == item ? .isSelected : [])
                }
            }
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.5)
        }
        .padding(.top, 4)
    }
}

// Полный список плейлистов из строки «Все» на вкладке.
struct PlaylistsListView: View {
    @Environment(AppState.self) var state
    @State private var showingCreateAlert = false
    @State private var newPlaylistName = ""

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(state.allPlaylists) { pl in
                    NavigationLink(value: pl) {
                        HStack(spacing: 14) {
                            PlaylistImageGrid(playlist: pl, size: 48)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(pl.name).font(.system(size: 16)).foregroundStyle(.primary)
                                Text(LibCount.songs(pl.trackcount)).font(.system(size: 13)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 100)
        }
        .squeezeMiniPlayer(state)
        .background { AmbientBackground() }
        .navigationTitle("Плейлисты")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCreateAlert = true
                } label: {
                    Image(systemName: "plus").font(.system(size: 16, weight: .bold))
                }
            }
        }
        .alert("Новый плейлист", isPresented: $showingCreateAlert) {
            TextField("Название плейлиста", text: $newPlaylistName)
            Button("Отмена", role: .cancel) { newPlaylistName = "" }
            Button("Создать") {
                let name = newPlaylistName
                newPlaylistName = ""
                Task {
                    _ = try? await API.shared.createPlaylist(name)
                    await state.loadPlaylists()
                }
            }
        } message: {
            Text("Введите название нового плейлиста.")
        }
        .task { await state.loadPlaylists() }
    }
}

enum LibItem: String, CaseIterable, Identifiable, Hashable {
    case folders = "Folders"
    case favoriteArtists = "Favorite Artists"
    case artists = "Artists"
    case favoriteAlbums = "Favorite Albums"
    case albums = "Albums"
    case playlists = "Playlists"
    case newestAlbums = "Newest Albums"
    case recentlyPlayed = "Recently Played"
    case songs = "Songs"
    case favoriteSongs = "Favorite Songs"
    case downloads = "Downloads"
    case dropbox = "Download by link"

    var id: String { rawValue }

    // Как пункт называется в русском интерфейсе.
    var title: String {
        switch self {
        case .folders: "Папки"
        case .favoriteArtists: "Любимые исполнители"
        case .artists: "Исполнители"
        case .favoriteAlbums: "Любимые альбомы"
        case .albums: "Альбомы"
        case .playlists: "Плейлисты"
        case .newestAlbums: "Новые альбомы"
        case .recentlyPlayed: "Недавно игравшее"
        case .songs: "Треки"
        case .favoriteSongs: "Любимые треки"
        case .downloads: "Загрузки"
        case .dropbox: "Скачать по ссылке"
        }
    }

    var icon: String {
        switch self {
        case .folders: "folder.fill"
        case .favoriteArtists: "heart.fill"
        case .artists: "music.mic"
        case .favoriteAlbums: "heart.fill"
        case .albums: "square.stack"
        case .playlists: "music.note.list"
        case .newestAlbums: "sparkles"
        case .recentlyPlayed: "clock.arrow.circlepath"
        case .songs: "music.note"
        case .favoriteSongs: "heart.fill"
        case .downloads: "arrow.down.circle.fill"
        case .dropbox: "link.badge.plus"
        }
    }

    var tintColor: Color {
        switch self {
        case .folders: .blue
        case .favoriteArtists, .favoriteAlbums, .favoriteSongs: .pink
        case .artists: .blue
        case .albums: .blue
        case .playlists: .purple
        case .newestAlbums: .orange
        case .recentlyPlayed: .green
        case .songs: .blue
        case .downloads: .green
        case .dropbox: .indigo
        }
    }
}
