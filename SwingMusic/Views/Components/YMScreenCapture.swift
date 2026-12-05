#if DEBUG
import SwiftUI
import UIKit

// Снимает экраны нового UI в стиле Яндекс Музыки прямо в симуляторе и складывает PNG
// в Documents/ym-screens. Запуск: одна строка в defaults, см. run-screens.sh.
@MainActor
enum YMScreenCapture {
    static func runIfRequested(state: AppState) {
        guard UserDefaults.standard.bool(forKey: "captureYMScreens") else { return }
        UserDefaults.standard.set(false, forKey: "captureYMScreens")
        Task { await captureAll(state: state) }
    }

    private static func captureAll(state: AppState) async {
        // Данные с сервера, если он настроен; иначе — встроенные примеры.
        var albums = (try? await API.shared.recentlyAdded(12)) ?? []
        var artists = (try? await API.shared.artists(limit: 6))?.items ?? []

        // В CI сервер с музыкой недоступен и `try?` возвращает пусто — берём встроенные
        // примеры, чтобы экраны вообще что-то рисовали. Раньше подстановка пропускалась,
        // когда сервер вернул не nil, а пустой массив, и снимки выходили чёрными.
        if albums.isEmpty { albums = [Self.sampleAlbum, Self.sampleAlbum2] }
        if artists.isEmpty { artists = [Self.sampleArtist] }

        let album = albums[0]
        var tracks = (try? await API.shared.albumTracks(album.albumhash)) ?? []
        if tracks.isEmpty { tracks = Self.sampleTracks }
        let artist = artists[0]

        await preload(Array(albums.prefix(2)) + [], tracks: Array(tracks.prefix(6)), artist: artist)
        // Первый проход нужен, чтобы .task во вьюхах успел подтянуть detail и перерисоваться;
        // ImageRenderer снимает синхронно, поэтому без паузы ловим пустой кадр.
        try? await Task.sleep(nanoseconds: 400_000_000)

        // Тёмная схема обязательна: без неё фон белый на белом.
        await shoot(
            name: "01-album",
            view: YMAlbumView(album: album, previewDetail: Self.previewAlbumDetail)
                .environment(state)
                .environment(\.colorScheme, .dark)
        )
        await shoot(
            name: "02-artist",
            view: YMArtistView(artist: artist, previewDetail: Self.previewArtistDetail(artist: artist))
                .environment(state)
                .environment(\.colorScheme, .dark)
        )
        // Простая проверка, что рендер вообще рисует текст (иначе экраны пустые).
        await shoot(
            name: "00-selftest",
            view: VStack(spacing: 12) {
                Text("SELFTEST").font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                Rectangle().fill(Color.red).frame(width: 200, height: 60)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
        )

        // Даём экрану «Сейчас играет» живую модель (state) и образец значений:
        // первый проход — чтобы вьюхи успели подтянуть детали, затем снимки.
        await shoot(
            name: "04-now-playing",
            view: YMNowPlayingView(
                overrides: YMNowPlayingOverrides(
                    isPlaying: true, time: 102, total: 232,
                    favorite: true, shuffle: true,
                    repeatIcon: "repeat.1", repeatLabel: "Repeat one", repeatOn: true
                )
            )
            .environment(state)
            .environment(\.colorScheme, .dark)
        )
        await shoot(
            name: "05-now-playing-paused",
            view: YMNowPlayingView(
                overrides: YMNowPlayingOverrides(
                    isPlaying: false, time: 46, total: 198, favorite: false
                )
            )
            .environment(state)
            .environment(\.colorScheme, .dark)
        )

        // Диагностика: тот же экран без ScrollView/фон-модификатора. Если и он чёрный —
        // проблема в самих вью/данных, а не в обёртке рендера.
        await shoot(
            name: "99-debug-album-header",
            view: VStack(spacing: 8) {
                Text("ALBUM DBG").font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
                Text("tracks=\(Self.previewAlbumDetail.tracks.count) title=\(Self.previewAlbumDetail.info.title)")
                    .font(.system(size: 14)).foregroundStyle(.white)
                Rectangle().fill(Color.appAccent).frame(width: 200, height: 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
        )

        print("📸 YM screens written to Documents/ym-screens")
        // Логируем, какие файлы получились:
        let fm = FileManager.default
        let screensDir = ComponentExporter.sharedDocsDir().appendingPathComponent("ym-screens")
        if let files = try? fm.contentsOfDirectory(at: screensDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for f in files {
                print("export: \(f.lastPathComponent)")
            }
        }
        // Прогон в CI закончился — выходим сами, чтобы шаг не висел.
        if UserDefaults.standard.bool(forKey: "captureYMExit") {
            try? await Task.sleep(nanoseconds: 500_000_000)
            exit(0)
        }
    }

    /// Рендер вьюхи в PNG 1170×2532 (iPhone 15 при scale 3 — 390×844pt).
    private static func shoot<V: View>(name: String, view: V) async {
        // Даём вьюхе отрисоваться до первого кадра — ImageRenderer снимает синхронно.
        await Task.yield()
        let renderer = ImageRenderer(content: view.frame(width: 390, height: 844))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let ui = renderer.uiImage, let data = ui.pngData() else {
            print("⚠️ capture failed: \(name)")
            return
        }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ym-screens", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("\(name).png"))
        print("✅ \(name).png \(Int(ui.size.width * ui.scale))×\(Int(ui.size.height * ui.scale))")
    }

    private static func preload(_ albums: [Album], tracks: [Track], artist: Artist?) async {
        var urls: [URL] = []
        for a in albums { if !a.image.isEmpty, let u = API.shared.img(a.image) { urls.append(u) } }
        for t in tracks { if !t.image.isEmpty, let u = API.shared.img(t.image) { urls.append(u) } }
        if let artist, !artist.image.isEmpty, let u = API.shared.artistImg(artist.image) { urls.append(u) }

        await withTaskGroup(of: Void.self) { group in
            for url in urls where Img.cache[url.absoluteString] == nil {
                group.addTask {
                    var req = URLRequest(url: url)
                    if let t = API.shared.token {
                        req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
                    }
                    if let (data, _) = try? await Net.session.data(for: req),
                       let ui = UIImage(data: data) {
                        await MainActor.run { Img.cache[url.absoluteString] = ui }
                    }
                }
            }
        }

        // Нет сети — рисуем градиентные обложки, чтобы экраны не были пустыми.
        for url in urls where Img.cache[url.absoluteString] == nil {
            let seed = abs(url.lastPathComponent.hashValue)
            await MainActor.run { Img.cache[url.absoluteString] = gradient(seed: seed) }
        }

    }

    private static func gradient(seed: Int) -> UIImage {
        let palettes: [[UIColor]] = [
            [UIColor(red: 0.36, green: 0.24, blue: 0.42, alpha: 1), UIColor(red: 0.06, green: 0.06, blue: 0.10, alpha: 1)],
            [UIColor(red: 0.13, green: 0.30, blue: 0.42, alpha: 1), UIColor(red: 0.05, green: 0.07, blue: 0.10, alpha: 1)],
            [UIColor(red: 0.42, green: 0.18, blue: 0.22, alpha: 1), UIColor(red: 0.08, green: 0.05, blue: 0.07, alpha: 1)],
        ]
        let cols = palettes[seed % palettes.count]
        let size = CGSize(width: 600, height: 600)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [cols[0].cgColor, cols[1].cgColor] as CFArray,
                locations: [0, 1]
            )!
            ctx.cgContext.drawLinearGradient(
                grad, start: .zero,
                end: CGPoint(x: size.width, y: size.height), options: []
            )
            let note = "♪" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 200, weight: .bold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.8),
            ]
            let sz = note.size(withAttributes: attrs)
            note.draw(
                at: CGPoint(x: (size.width - sz.width) / 2, y: (size.height - sz.height) / 2),
                withAttributes: attrs
            )
        }
    }

    // MARK: - Примеры данных

    private static func decode<T: Decodable>(_ json: String) -> T {
        try! JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    static var sampleAlbum: Album {
        decode(#"{"albumhash":"sample","title":"Midnight Tapes","image":"sample.jpg","date":1704067200,"duration":2890,"trackcount":12,"albumartists":[{"name":"Aurora Lane","artisthash":"a1"}]}"#)
    }
    static var sampleAlbum2: Album {
        decode(#"{"albumhash":"sample2","title":"Neon District","image":"sample2.jpg","date":1672531200,"duration":2410,"trackcount":9,"albumartists":[{"name":"Aurora Lane","artisthash":"a1"}]}"#)
    }
    static var sampleArtist: Artist {
        decode(#"{"artisthash":"a1","name":"Aurora Lane","image":"sample.jpg","trackcount":84,"albumcount":6,"duration":21340}"#)
    }
    static var sampleTracks: [Track] {
        (1...6).map { i in
            decode(#"{"trackhash":"t\#(i)","title":"Track \#(i)","album":"Midnight Tapes","albumhash":"sample","duration":204,"filepath":"/x.mp3","image":"sample.jpg","trackno":\#(i),"disc":1,"date":1704067200,"bitrate":320,"artists":[{"name":"Aurora Lane","artisthash":"a1"}],"albumartists":[{"name":"Aurora Lane","artisthash":"a1"}],"artisthashes":["a1"]}"#)
        }
    }

    // Готовые detail-объекты для снимков: ImageRenderer не запускает .task, поэтому
    // экраны альбома и артиста получают данные сразу, иначе кадр выходит чёрным.
    static var previewAlbumDetail: AlbumDetail {
        AlbumDetail(info: sampleAlbum, tracks: sampleTracks)
    }

    static func previewArtistDetail(artist: Artist) -> ArtistDetail {
        let json = #"{"artist":{"artisthash":"\#(artist.artisthash)","name":"\#(artist.name)","image":"sample.jpg","trackcount":84,"albumcount":2,"duration":21340},"tracks":[\#(sampleTracksJSON)],"albums":{"albums":[\#(albumJSON(sampleAlbum)),\#(albumJSON(sampleAlbum2))]}}"#
        return decode(json)
    }

    private static var sampleTracksJSON: String {
        (1...6).map { i in
            #"{"trackhash":"t\#(i)","title":"Track \#(i)","album":"Midnight Tapes","albumhash":"sample","duration":204,"filepath":"/x.mp3","image":"sample.jpg","trackno":\#(i),"disc":1,"date":1704067200,"bitrate":320,"artists":[{"name":"Aurora Lane","artisthash":"a1"}],"albumartists":[{"name":"Aurora Lane","artisthash":"a1"}],"artisthashes":["a1"]}"#
        }.joined(separator: ",")
    }

    private static func albumJSON(_ a: Album) -> String {
        #"{"albumhash":"\#(a.albumhash)","title":"\#(a.title)","image":"\#(a.image)","date":1704067200,"duration":2890,"trackcount":12,"albumartists":[{"name":"Aurora Lane","artisthash":"a1"}]}"#
    }
}

// Плеер-бар без живого плеера: статичный трек для рендера.
private struct YMPlayerBarPreview: View {
    let track: Track
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.08))
                if let url = API.shared.img(track.image) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Image(systemName: "music.note").foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(track.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 20) {
                Image(systemName: "backward.fill").font(.system(size: 15))
                Image(systemName: "pause.fill").font(.system(size: 22))
                Image(systemName: "forward.fill").font(.system(size: 15))
            }

            Spacer(minLength: 8)
            Text("1:32").font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
            Image(systemName: "list.bullet").font(.system(size: 17))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.12))
                    Capsule().fill(Color.appAccent).frame(width: geo.size.width * 0.42)
                }
            }
            .frame(height: 2)
            .padding(.horizontal, 12)
        }
    }
}
#endif
