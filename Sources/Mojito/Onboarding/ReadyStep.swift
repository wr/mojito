import SwiftUI

struct ReadyStep: View {
    /// Shows where the app lives, starting from the icon's frame on screen.
    let greet: (CGRect?) -> Void

    @State private var iconFrame: CGRect?
    @State private var dropped = false
    @State private var landings = 0
    @State private var hops = 0
    @State private var hopping = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let side: CGFloat = 132

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: reduceMotion ? .center : .bottom) {
                if reduceMotion {
                    icon(AppInfo.appIcon).background(ScreenFrameReader { iconFrame = $0 }).entrance(0)
                } else {
                    EmojiPile(landings: landings, hops: hops, iconSide: Self.side)
                    droppingIcon
                }
            }
            .frame(width: OnboardingStage.size.width, height: OnboardingStep.ready.stageHeight)
            .clipped()
            .accessibilityHidden(true)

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
        .task {
            guard !reduceMotion else {
                try? await Task.sleep(for: .milliseconds(900))
                if !Task.isCancelled { greet(iconFrame) }
                return
            }
            // Once the stage has its height.
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.timingCurve(0.55, 0.085, 0.68, 0.53, duration: 0.4)) { dropped = true }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            landings += 1
            // Once most of the emoji are down.
            try? await Task.sleep(for: .milliseconds(1900))
            if !Task.isCancelled { greet(iconFrame) }
        }
    }

    @ViewBuilder
    private func icon(_ image: NSImage?) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .frame(width: Self.side, height: Self.side)
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
        }
    }

    private var droppingIcon: some View {
        Button(action: hop) { icon(AppInfo.appIcon) }
            .buttonStyle(.plain)
            .pointingHand()
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: landings) { view, scale in
                view.scaleEffect(scale, anchor: UnitPoint(x: 0.5, y: 1 - EmojiPile.iconMargin))
            } keyframes: { _ in
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.82, duration: 0.07)
                    SpringKeyframe(1, duration: 0.55, spring: .bouncy)
                }
                KeyframeTrack(\.width) {
                    CubicKeyframe(1.1, duration: 0.07)
                    SpringKeyframe(1, duration: 0.55, spring: .bouncy)
                }
            }
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: hops) { view, lift in
                view.offset(y: -lift)
            } keyframes: { _ in
                CubicKeyframe(44, duration: Self.hopTime / 2, startVelocity: 440, endVelocity: 0)
                CubicKeyframe(0, duration: Self.hopTime / 2, startVelocity: 0, endVelocity: -440)
            }
            .offset(y: dropped ? 0 : -OnboardingStep.ready.stageHeight)
            // Where it comes to rest, wherever it is now.
            .background(ScreenFrameReader { iconFrame = $0 })
            // The drawn icon stands on the edge, not the empty margin around it.
            .offset(y: Self.side * EmojiPile.iconMargin)
    }

    private static let hopTime = 0.4

    private func hop() {
        guard dropped, !hopping else { return }
        hopping = true
        hops += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hopTime) {
            hopping = false
            landings += 1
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
