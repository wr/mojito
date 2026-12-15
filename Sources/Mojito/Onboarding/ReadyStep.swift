import SwiftUI

struct ReadyStep: View {
    /// Shows where the app lives, starting from the icon's frame on screen.
    let greet: (CGRect?) -> Void
    /// Takes a pulse from the icon's centre to the rest of the display.
    let glow: (CGPoint) -> Void

    @State private var iconFrame: CGRect?
    @State private var presses = 0
    @State private var pulses = 0
    @State private var reach: CGFloat = 760
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let side: CGFloat = 148
    private static let center = CGPoint(x: OnboardingStage.size.width / 2, y: 165)
    /// How long the icon draws in before it lets a pulse go.
    private static let pressTime = 0.2

    var body: some View {
        VStack(spacing: 0) {
            icon
                .entrance(0)
                .background(ScreenFrameReader { iconFrame = $0 })
                .frame(height: Self.center.y * 2)
                .accessibilityHidden(true)

            OnboardingCopy(
                title: Text("\(AppInfo.displayName) is ready"),
                subtitle: Text("Find it in the menu bar whenever you need it."),
                size: 30
            )
            // Puts the icon halfway between the top of the window and the title.
            .padding(.top, -8)

            DiscordInvite()
                .frame(width: 440)
                .padding(.top, 20)
                .entrance(2)
        }
        .background(alignment: .top) {
            WindowGlow(center: Self.center, reach: reach, pulses: pulses)
        }
        .task {
            // Once the icon has settled.
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { return }
            pulse()
            // As the glow starts to leave the display.
            try? await Task.sleep(for: .seconds(Self.pressTime + RippleView.duration + 0.2))
            if !Task.isCancelled { greet(iconFrame) }
        }
    }

    @ViewBuilder
    private var icon: some View {
        if let image = AppInfo.appIcon {
            Button(action: pulse) {
                Image(nsImage: image)
                    .resizable()
                    .frame(width: Self.side, height: Self.side)
                    .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
            }
            .buttonStyle(.plain)
            .pointingHand()
            .keyframeAnimator(initialValue: CGFloat(1), trigger: presses) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                CubicKeyframe(0.9, duration: Self.pressTime)
                SpringKeyframe(1, duration: 0.7, spring: .init(duration: 0.4, bounce: 0.55))
            }
        }
    }

    private func pulse() {
        guard !reduceMotion else { return send() }
        presses += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pressTime, execute: send)
    }

    private func send() {
        if let iconFrame {
            let origin = CGPoint(x: iconFrame.midX, y: iconFrame.midY)
            reach = ScreenGlow.reach(from: origin) ?? reach
            glow(origin)
        }
        pulses += 1
    }
}

/// Same words and purple as the Discord invitation in the Wells Workshop shop's
/// order emails, on a clear card because the purple one clashes with the glow.
private struct DiscordInvite: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme

    private let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    private static let ink = adaptive(light: 0x282442, dark: 0xE4E0FA)
    private static let link = adaptive(light: 0x4934B7, dark: 0xB4A8FF)

    var body: some View {
        // The whole card is the button, so the link phrase is styled rather than a real link.
        Button { openURL(AppInfo.discordURL) } label: {
            HStack(spacing: 10) {
                Image("DiscordIcon")
                    .resizable()
                    .frame(width: 36, height: 36)
                Text(message)
                    .foregroundStyle(Self.ink)
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(EdgeInsets(top: 14, leading: 12, bottom: 14, trailing: 16))
            .background(.white.opacity(colorScheme == .dark ? 0.09 : 0.62), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .pointingHand()
    }

    /// The bracketed phrase marks which words get the link styling; its target is ignored.
    private var message: AttributedString {
        var text = AttributedString(localized: "[Join the Wells Workshop Discord](discord) to get help, share ideas, and connect with other \(AppInfo.displayName) users.")
        let linked = text.runs.filter { $0.link != nil }.map(\.range)
        for range in linked {
            text[range].link = nil
            text[range].swiftUI.foregroundColor = Self.link
            text[range].swiftUI.underlineStyle = .single
        }
        return text
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
                           green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: 1)
        })
    }
}
