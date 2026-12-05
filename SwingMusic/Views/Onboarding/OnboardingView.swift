import SwiftUI

// Онбординг при первом запуске: три экрана в стиле макета (тёмный фон, фиолетовый
// акцент, крупные иллюстрации на градиентах). Внизу — индикатор страниц, кнопка
// «Далее»/«Готово» и «Пропустить». В конце ставится флаг onboardingDone и
// приложение переходит к логину.
struct OnboardingView: View {
    /// Вызывается, когда онбординг пройден или пропущен.
    let onFinish: () -> Void

    @State private var page = 0

    private var pages: [OnboardingPage] {
        [
            OnboardingPage(
                title: "Открывай новую музыку",
                subtitle: "Рекомендации, плейлисты и новинки — всё в одном месте, под рукой.",
                illustration: .discover
            ),
            OnboardingPage(
                title: "Сохраняй любимое",
                subtitle: "Любимые треки и альбомы всегда доступны — офлайн тоже.",
                illustration: .favorites
            ),
            OnboardingPage(
                title: "Слушай везде",
                subtitle: "Телефон, планшет, часы и колонка — единая библиотека на всех устройствах.",
                illustration: .everywhere
            )
        ]
    }

    // Последняя страница: кнопка меняется на «Готово».
    private var onLastPage: Bool { page >= pages.count - 1 }

    var body: some View {
        ZStack {
            // Плотный тёмный фон под всем содержимым — как в YMAlbumView.
            OnboardingBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 8)
                // Свайп страниц + переход по нажатию кнопки.
                TabView(selection: $page) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                        OnboardingPageView(page: item, isActive: page == index)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                Spacer(minLength: 8)
                bottomBar
            }
        }
        .preferredColorScheme(.dark)
    }

    // Шапка: логотип и «Пропустить».
    private var topBar: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.appAccent)
                Text("Swing Music")
                    .font(.system(size: 17, weight: .semibold))
            }
            Spacer()
            Button {
                finish()
            } label: {
                Text("Пропустить")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(onLastPage ? 0 : 1)
            .disabled(onLastPage)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .animation(.easeInOut(duration: 0.2), value: onLastPage)
    }

    // Низ: точки-индикаторы и основная кнопка.
    private var bottomBar: some View {
        VStack(spacing: 20) {
            PageDots(count: pages.count, page: page)
                .animation(.easeInOut(duration: 0.25), value: page)

            Button {
                if onLastPage {
                    finish()
                } else {
                    withAnimation(.easeInOut(duration: 0.3)) { page += 1 }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(onLastPage ? "Готово" : "Далее")
                        .font(.system(size: 17, weight: .semibold))
                    Image(systemName: onLastPage ? "checkmark" : "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Color.appAccent, in: Capsule(style: .continuous))
                .foregroundStyle(.white)
                .shadow(color: Color.appAccent.opacity(0.45), radius: 16, y: 6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    // Фиксирует флаг и отдаёт управление приложению (дальше — экран логина).
    private func finish() {
        UserDefaults.standard.set(true, forKey: OnboardingView.doneKey)
        onFinish()
    }

    /// Ключ флага «онбординг пройден».
    static let doneKey = "onboardingDone"

    /// Показывать ли онбординг сейчас.
    ///
    /// В DEBUG при запуске снимков CI (`-captureYMScreens YES`) онбординг не показываем:
    /// скрины должны снимать рабочие экраны, а не приветствие. Там же сразу пишем флаг,
    /// чтобы после прогона снимков обычный запуск не упирался в онбординг.
    static func shouldShow() -> Bool {
        if UserDefaults.standard.bool(forKey: doneKey) { return false }
        #if DEBUG
        // Аргумент парсится целиком (`-captureYMScreens YES`), а не через bool(forKey:) —
        // так строка "YES" не попадает в warning'и UserDefaults.
        if ProcessInfo.processInfo.arguments.contains("-captureYMScreens") {
            UserDefaults.standard.set(true, forKey: doneKey)
            return false
        }
        #endif
        return true
    }
}

// MARK: - Модель страницы

private struct OnboardingPage {
    let title: String
    let subtitle: String
    let illustration: Illus

    enum Illus { case discover, favorites, everywhere }
}

// MARK: - Фон

private struct OnboardingBackground: View {
    var body: some View {
        ZStack {
            Color.black
            // Мягкое фиолетовое свечение сверху и тёмный низ — как в плеере.
            LinearGradient(
                colors: [
                    Color.appAccent.opacity(0.32),
                    Color(red: 0.10, green: 0.06, blue: 0.22).opacity(0.6),
                    Color.black
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Color.appAccent.opacity(0.28), .clear],
                center: .init(x: 0.5, y: 0.32),
                startRadius: 0,
                endRadius: 380
            )
            .blendMode(.plusLighter)
        }
    }
}

// MARK: - Страница

private struct OnboardingPageView: View {
    let page: OnboardingPage
    let isActive: Bool

    @State private var appeared = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 0)
            illustration
                .frame(maxWidth: 320)
                .aspectRatio(1.15, contentMode: .fit)
                .scaleEffect(appeared ? 1 : 0.88)
                .opacity(appeared ? 1 : 0)
            VStack(spacing: 12) {
                Text(page.title)
                    .font(.system(size: 28, weight: .bold))
                    .multilineTextAlignment(.center)
                Text(page.subtitle)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .padding(.horizontal, 12)
            }
            .offset(y: appeared ? 0 : 14)
            .opacity(appeared ? 1 : 0)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        // Появление — при входе на страницу, чтобы смена экранов ощущалась живой.
        .onAppear { animateIn() }
        .onChange(of: isActive) { _, active in if active { animateIn() } }
    }

    private func animateIn() {
        guard isActive else { return }
        appeared = false
        withAnimation(.easeOut(duration: 0.45)) { appeared = true }
    }

    @ViewBuilder
    private var illustration: some View {
        switch page.illustration {
        case .discover: DiscoverIllustration()
        case .favorites: FavoritesIllustration(isActive: isActive)
        case .everywhere: EverywhereIllustration()
        }
    }
}

// MARK: - Иллюстрация 1: «Открывай новую музыку»

private struct DiscoverIllustration: View {
    @State private var spin = false

    var body: some View {
        ZStack {
            // Диск: фиолетовый градиент и концентрические бороздки.
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.appAccent, Color(red: 0.30, green: 0.10, blue: 0.55)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 220, height: 220)
                .overlay(
                    ForEach(0..<5, id: \.self) { i in
                        Circle()
                            .strokeBorder(.white.opacity(0.10 - Double(i) * 0.015), lineWidth: 1)
                            .padding(CGFloat(18 + i * 18))
                    }
                )
                .overlay(
                    Circle()
                        .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                        .padding(6)
                )
                .shadow(color: Color.appAccent.opacity(0.55), radius: 30, y: 10)
                // Медленное вращение, как у пластинки.
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(.linear(duration: 18).repeatForever(autoreverses: false), value: spin)

            // Центральная наклейка с ното́й.
            Circle()
                .fill(Color.white.opacity(0.92))
                .frame(width: 74, height: 74)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Color.appAccent)
                )

            // Плавающие карточки «новинок» вокруг диска.
            floatingNote(icon: "music.note.list", angle: -50, radius: 150, size: 54)
            floatingNote(icon: "sparkles", angle: 200, radius: 158, size: 44)
            floatingNote(icon: "waveform", angle: 130, radius: 165, size: 40)
        }
        .onAppear { spin = true }
    }

    private func floatingNote(icon: String, angle: Double, radius: CGFloat, size: CGFloat) -> some View {
        let rad = angle * .pi / 180
        return Image(systemName: icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Color.appAccent)
            .frame(width: size, height: size)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            .offset(x: cos(rad) * radius, y: sin(rad) * radius * 0.72)
    }
}

// MARK: - Иллюстрация 2: «Сохраняй любимое»

private struct FavoritesIllustration: View {
    let isActive: Bool

    var body: some View {
        ZStack {
            // Световой круг за сердцем.
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.appAccent.opacity(0.55), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 170
                    )
                )

            // Исходящие «волны» — контуры, подчёркивающие акцент.
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .strokeBorder(Color.appAccent.opacity(0.20 - Double(i) * 0.05), lineWidth: 1.5)
                    .frame(width: 170 + CGFloat(i) * 46, height: 170 + CGFloat(i) * 46)
            }

            // Парящие сердечки: у каждого своя траектория и задержка.
            // Запускаются только когда страница активна, чтобы не крутились впустую.
            ForEach(Array(Self.hearts.enumerated()), id: \.offset) { index, heart in
                FloatingHeart(spec: heart, run: isActive, index: index)
            }

            // Главное сердце — фиолетовый градиент с бликом.
            Image(systemName: "heart.fill")
                .font(.system(size: 132, weight: .regular))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.80, green: 0.50, blue: 1.0),
                            Color.appAccent,
                            Color(red: 0.36, green: 0.12, blue: 0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.appAccent.opacity(0.7), radius: 34)
                .overlay(
                    Image(systemName: "heart.fill")
                        .font(.system(size: 132, weight: .regular))
                        .foregroundStyle(.white.opacity(0.18))
                        .offset(x: -4, y: -4)
                        .mask(
                            LinearGradient(colors: [.white, .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                )
        }
    }

    // Спецификации парящих сердечек: смещение, размер, длительность.
    struct HeartSpec {
        let x: CGFloat
        let size: CGFloat
        let duration: Double
    }

    private static let hearts: [HeartSpec] = [
        HeartSpec(x: -118, size: 26, duration: 3.2),
        HeartSpec(x: 112, size: 20, duration: 3.8),
        HeartSpec(x: -54, size: 16, duration: 3.0),
        HeartSpec(x: 66, size: 30, duration: 4.2),
        HeartSpec(x: 150, size: 14, duration: 3.5)
    ]
}

private struct FloatingHeart: View {
    let spec: FavoritesIllustration.HeartSpec
    let run: Bool
    let index: Int

    @State private var rise = false

    // Задержка по порядку: сердечки вылетают волной.
    private var delay: Double { Double(index) * 0.55 }

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: spec.size, weight: .semibold))
            .foregroundStyle(
                LinearGradient(
                    colors: [Color(red: 0.82, green: 0.55, blue: 1.0), Color.appAccent.opacity(0.7)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            // Поднимается вверх, немного уходит в сторону и исчезает.
            .offset(x: spec.x + (rise ? spec.x * 0.12 : 0), y: rise ? -190 : 40)
            .scaleEffect(rise ? 1.15 : 0.6)
            .opacity(rise ? 0 : 0.9)
            .onChange(of: run) { _, active in animate(active) }
            .onAppear { animate(run) }
            .onChange(of: index) { _, _ in animate(run) }
    }

    private func animate(_ active: Bool) {
        rise = false
        guard active else { return }
        withAnimation(
            .easeOut(duration: spec.duration)
            .repeatForever(autoreverses: false)
            .delay(delay)
        ) {
            rise = true
        }
    }
}

// MARK: - Иллюстрация 3: «Слушай везде»

// Ноутбук, телефон, часы и колонка — только контуром, общий фиолетовый цвет.
// SF Symbols устройства рисуются контурным шрифтом в фиолетовом, ноутбук и
// колонка — собственной формой (у SF Symbols нет ноутбука нужной формы).
private struct EverywhereIllustration: View {
    @State private var pulse = false

    private let accent = Color.appAccent

    var body: some View {
        ZStack {
            // Общий «лучик» между устройствами.
            Circle()
                .fill(
                    RadialGradient(
                        colors: [accent.opacity(0.22), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 150
                    )
                )
                .scaleEffect(pulse ? 1.08 : 0.96)
                .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: pulse)

            VStack(spacing: 18) {
                // Верхний ряд: ноутбук и телефон, выровнены по основанию ноутбука.
                HStack(alignment: .bottom, spacing: 28) {
                    LaptopOutline()
                        .frame(width: 150, height: 100)
                    PhoneOutline()
                        .frame(width: 52, height: 92)
                }

                // Нижний ряд: часы и колонка.
                HStack(spacing: 60) {
                    WatchOutline()
                        .frame(width: 54, height: 68)
                    SpeakerOutline()
                        .frame(width: 62, height: 84)
                }
            }
        }
        .onAppear { pulse = true }
    }
}

// Ноутбук: экран-прямоугольник и подставка.
private struct LaptopOutline: View {
    let color = Color.appAccent

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let screenH = h * 0.72
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: w * 0.045, style: .continuous)
                    .strokeBorder(color, lineWidth: 3)
                    .frame(width: w * 0.78, height: screenH)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: w * 0.14, weight: .semibold))
                            .foregroundStyle(color)
                    )
                // База — трапеция.
                LaptopBase()
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                    .frame(width: w, height: h - screenH)
                    .offset(y: screenH - 1)
            }
            .frame(width: w, height: h, alignment: .top)
        }
    }
}

private struct LaptopBase: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let inset = rect.width * 0.11
        p.move(to: CGPoint(x: rect.minX + inset, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// Телефон: контур корпуса, динамик и «экран».
private struct PhoneOutline: View {
    let color = Color.appAccent

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            RoundedRectangle(cornerRadius: w * 0.24, style: .continuous)
                .strokeBorder(color, lineWidth: 3)
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(color)
                        .frame(width: w * 0.3, height: 4)
                        .padding(.top, 6)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: w * 0.08, style: .continuous)
                        .strokeBorder(color.opacity(0.45), lineWidth: 1.5)
                        .padding(6)
                )
        }
    }
}

// Часы: скруглённый прямоугольник и ремешок сверху/снизу.
private struct WatchOutline: View {
    let color = Color.appAccent

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let caseH = h * 0.62
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(color, lineWidth: 2.5)
                    .frame(width: w * 0.42, height: h * 0.19)
                RoundedRectangle(cornerRadius: w * 0.30, style: .continuous)
                    .strokeBorder(color, lineWidth: 3)
                    .frame(width: w, height: caseH)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: w * 0.26, weight: .semibold))
                            .foregroundStyle(color)
                    )
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(color, lineWidth: 2.5)
                    .frame(width: w * 0.42, height: h * 0.19)
            }
            .frame(width: w, height: h)
        }
    }
}

// Колонка: контур корпуса с диффузором и «ножками».
private struct SpeakerOutline: View {
    let color = Color.appAccent

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.22, style: .continuous)
                    .strokeBorder(color, lineWidth: 3)
                Circle()
                    .strokeBorder(color.opacity(0.8), lineWidth: 2.5)
                    .frame(width: w * 0.56, height: w * 0.56)
                    .offset(y: -h * 0.13)
                Circle()
                    .fill(color.opacity(0.9))
                    .frame(width: w * 0.14, height: w * 0.14)
                    .offset(y: -h * 0.13)
                Capsule()
                    .fill(color.opacity(0.9))
                    .frame(width: w * 0.34, height: 3)
                    .offset(y: h * 0.30)
            }
            .frame(width: w, height: h)
        }
    }
}

// MARK: - Индикатор страниц

private struct PageDots: View {
    let count: Int
    let page: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule(style: .continuous)
                    .fill(i == page ? Color.appAccent : Color.white.opacity(0.22))
                    .frame(width: i == page ? 22 : 8, height: 8)
            }
        }
        .frame(height: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Страница \(page + 1) из \(count)")
    }
}

#Preview {
    OnboardingView { }
}
