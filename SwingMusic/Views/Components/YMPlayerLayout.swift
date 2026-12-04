import Foundation

// Геометрия плеер-бара — отдельно от вьюхи, чтобы поведения
// можно было проверять тестами без симулятора.

enum YMPlayerLayout {
    /// Ширина заполненной части полосы прогресса.
    /// Ноль длительности (поток ещё не начался) — полосы нет, а не деление на ноль.
    static func progressWidth(total: Double, time: Double, width: Double) -> Double {
        guard total > 0, width > 0 else { return 0 }
        let fraction = min(1, max(0, time / total))
        return width * fraction
    }

    /// Подпись справа: «1:05» / «1:05:00». Отрицательное или нечисловое время — «0:00».
    static func timeLabel(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let s = Int(seconds.rounded(.down))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }

    /// Сколько треков ещё впереди — для бейджа очереди.
    static func upcomingCount(queueSize: Int, index: Int) -> Int {
        guard queueSize > 0, index >= 0 else { return 0 }
        return max(0, queueSize - index - 1)
    }
}
