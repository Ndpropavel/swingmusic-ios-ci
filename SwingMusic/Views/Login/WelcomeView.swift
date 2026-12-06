
import SwiftUI

// Welcome / Splash screen after onboarding. Matches the nloverx Music mockup:
// dark background, purple accent, big Play button with rings, "Начать" + "Войти".
struct WelcomeView: View {
    let onStart: () -> Void       // tap "Начать" -> show server config
    let onSignIn: () -> Void      // tap "Войти" -> same for now (could deep-link to QR)

    var body: some View {
        ZStack {
            // Dark background with subtle purple glow
            Color.black.ignoresSafeArea()
            RadialGradient(
                colors: [Color.appAccent.opacity(0.25), .clear],
                center: .center, startRadius: 0, endRadius: 400
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 60)

                // Logo + title
                VStack(spacing: 16) {
                    Image(systemName: "waveform.circle.fill")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(Color.appAccent)
                    Text("nloverx Music")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Твоя музыка. Всегда рядом.")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                .padding(.bottom, 40)

                // Big Play button with concentric rings
                ZStack {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .strokeBorder(Color.white.opacity(0.12 - Double(i)*0.02), lineWidth: 1.5)
                            .padding(CGFloat(30 + i*28))
                    }
                    Circle()
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 2)
                        .padding(6)

                    Button { onStart() } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 96, height: 96)
                            .background(Color.white, in: Circle())
                            .shadow(color: Color.appAccent.opacity(0.5), radius: 30, y: 10)
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 280, height: 280)
                .padding(.bottom, 48)

                // Primary button: Начать
                Button { onStart() } label: {
                    Text("Начать")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.appAccent, in: Capsule(style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 40)
                .padding(.bottom, 16)

                // Secondary: Войти
                Button { onSignIn() } label: {
                    Text("Войти")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
                .padding(.bottom, 40)

                Spacer(minLength: 0)
            }
        }
        .preferredColorScheme(.dark)
    }
}
