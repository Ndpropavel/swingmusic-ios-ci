import Foundation

// Подпись под именем артиста: «12 albums · 143 tracks · 8:12:40».
// Вынесено из вьюхи, чтобы проверялось тестами.

enum YMArtistSubtitle {
    static func text(albumCount: Int?, trackCount: Int?, durationSeconds: Int?) -> String {
        var parts: [String] = []

        if let albums = albumCount, albums > 0 {
            parts.append("\(albums) " + (albums == 1 ? "album" : "albums"))
        }
        if let tracks = trackCount, tracks > 0 {
            parts.append("\(tracks) " + (tracks == 1 ? "track" : "tracks"))
        }
        if let duration = durationSeconds, duration > 0 {
            parts.append(longDuration(duration))
        }

        return parts.joined(separator: " · ")
    }

    /// Длительность целой дискографии: «8:12:40» или «12:40», когда меньше часа.
    static func longDuration(_ seconds: Int) -> String {
        guard seconds > 0 else { return "0:00" }
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    /// Сколько альбомов показывать в разделе «Альбомы»: не больше десяти,
    /// а если есть что показать ещё — помечаем, что список обрезан.
    static func visibleAlbums<T>(_ albums: [T], limit: Int = 10) -> (shown: [T], hasMore: Bool) {
        guard limit > 0 else { return ([], !albums.isEmpty) }
        if albums.count <= limit { return (albums, false) }
        return (Array(albums.prefix(limit)), true)
    }
}
