import CoreGraphics

// Геометрия полноэкранного «Сейчас играет» под макет nloverx Music:
// обложка почти во всю ширину, ряды управления, пилюля устройства.
// Отдельно от вьюхи, чтобы проверялось тестами без симулятора.
enum YMNowPlayingLayout {
    /// Обложка: квадрат по ширине минус поля, но не выше доступной высоты.
    static func coverSide(availableWidth: CGFloat, topSpace: CGFloat, bottomSpace: CGFloat) -> CGFloat {
        let w = max(0, availableWidth)
        let h = max(0, topSpace - bottomSpace)
        return max(0, min(w, h))
    }

    /// 0…1 для полосы перемотки. Нет длительности (поток) — ноль, а не деление на ноль.
    static func progressFraction(total: Double, time: Double) -> Double {
        guard total > 0, time.isFinite else { return 0 }
        return min(1, max(0, time / total))
    }

    /// Название устройства для пилюли.
    static func deviceName(isCellular: Bool) -> String {
        isCellular ? "iPhone" : "This iPhone"
    }
}
