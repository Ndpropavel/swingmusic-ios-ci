import Foundation

// Заголовок страницы альбома: что писать под названием и как считать длительность.
// Вынесено из вьюхи, чтобы проверялось тестами.

enum YMAlbumSubtitle {
    /// «12 tracks · 2021 · 48:12»
    /// Считает треки по списку, если сервер не сказал количество,
    /// и по трекам же — суммарную длительность, когда её нет в метаданных.
    static func text(trackCount: Int?, loadedTracks: Int, date: Int?, serverDuration: Int?, trackDurations: [Int]) -> String {
        var parts: [String] = []

        let count = (trackCount ?? 0) > 0 ? trackCount! : loadedTracks
        if count > 0 {
            parts.append("\(count) " + (count == 1 ? "track" : "tracks"))
        }

        if let date {
            parts.append(Date(timeIntervalSince1970: TimeInterval(date))
                .formatted(.dateTime.year()))
        }

        if let total = totalSeconds(serverDuration: serverDuration, trackDurations: trackDurations), total > 0 {
            parts.append(YMPlayerLayout.timeLabel(Double(total)))
        }

        return parts.joined(separator: " · ")
    }

    /// Длительность из метаданных альбома, иначе сумма треков. Пустой список — nil.
    static func totalSeconds(serverDuration: Int?, trackDurations: [Int]) -> Int? {
        if let d = serverDuration, d > 0 { return d }
        guard !trackDurations.isEmpty else { return nil }
        let sum = trackDurations.reduce(0, +)
        return sum > 0 ? sum : nil
    }
}
