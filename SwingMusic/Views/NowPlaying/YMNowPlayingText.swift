import Foundation

// Что показывать под названием трека в полноэкранном «Сейчас играет»:
// имя исполнителя, а если у трека есть фиты — они через запятую.
// Логика отдельно от вьюхи, чтобы проверялась тестами.

enum YMNowPlayingText {
    /// «Скриптонит» / «Скриптонит, Truwer, Jillzay»
    static func artistLine(artists: [String]) -> String {
        let names = artists
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return names.isEmpty ? "Unknown Artist" : names.joined(separator: ", ")
    }

    /// «Название · Альбом», но пустые части не оставляют лишних точек.
    static func titleLine(title: String, album: String) -> String {
        var parts: [String] = []
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = album.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { parts.append(t) }
        if !a.isEmpty { parts.append(a) }
        return parts.joined(separator: " · ")
    }
}
