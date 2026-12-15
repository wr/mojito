import SwiftUI

struct ReadyStep: View {
    let scene: SodaScene
    /// Shows where the app lives, starting from the bubble's frame on screen.
    let greet: (CGRect?) -> Void

    @State private var bubble: CGRect?
    @State private var floating = false

    var body: some View {
        VStack(spacing: 0) {
            GlassBubble(diameter: 168) {
                if let icon = AppInfo.appIcon {
                    Image(nsImage: icon).resizable().frame(width: 112, height: 112)
                }
            }
            .background(ScreenFrameReader { bubble = $0 })
            .offset(y: floating ? -5 : 5)
            .animation(scene.reduceMotion ? nil : .easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: floating)
            .frame(height: OnboardingStep.ready.stageHeight)
            .accessibilityHidden(true)
            .entrance(0)

            OnboardingCopy(
                title: Text("\(AppInfo.displayName) is ready"),
                subtitle: Text("Find it in the menu bar whenever you need it."),
                size: 30
            )
            .padding(.top, 24)

            DiscordInvite()
                .frame(width: 440)
                .padding(.top, 20)
                .entrance(2)
        }
        .onAppear { floating = true }
        .task {
            for (index, glyph) in ["🎉", "🍋‍🟩", "✨", "💚"].enumerated() {
                scene.celebrate(glyph, count: 4)
                try? await Task.sleep(for: .milliseconds(260))
                guard !Task.isCancelled else { return }
                // Once the bubble has settled and the first few are rising.
                if index == 3 { greet(bubble) }
            }
        }
    }
}

/// Same look as the Discord invitation in the Wells Workshop shop's order emails.
private struct DiscordInvite: View {
    @Environment(\.openURL) private var openURL

    private static let background = adaptive(light: 0xF7F5FF, dark: 0x2B2840)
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
            .background(Self.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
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
