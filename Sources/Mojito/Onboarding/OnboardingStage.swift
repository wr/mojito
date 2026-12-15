import SwiftUI

/// The top of the onboarding window: a quiet backdrop that stays put while the
/// screens change in front of it.
struct OnboardingStage: View {
    static let size = CGSize(width: 600, height: 400)

    let height: CGFloat

    private var window: CGSize { OnboardingRoot.windowSize }
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            glow(tone.left, diameter: 460, x: -230, y: 130)
            glow(tone.right, diameter: 520, x: 250, y: -150)
            glow(tone.low, diameter: 420, x: 130, y: 220)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        // Drawn for the whole window, so nothing shifts as the height changes.
        .frame(height: window.height, alignment: .top)
        .background {
            LinearGradient(colors: [tone.top, tone.bottom], startPoint: .topLeading,
                           endPoint: UnitPoint(x: 1, y: Self.size.height / window.height))
        }
        .drawingGroup()
        .frame(height: height, alignment: .top)
        .clipped()
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, diameter: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0, endRadius: diameter / 2))
            .frame(width: diameter, height: diameter)
            .offset(x: x, y: y)
    }

    private var tone: (top: Color, bottom: Color, left: Color, right: Color, low: Color) {
        func rgb(_ hex: UInt32) -> Color {
            Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        return colorScheme == .dark
            ? (rgb(0x12332B), rgb(0x1A3A2C), rgb(0x1F5A48), rgb(0x3F5A24), rgb(0x0E2A2A))
            : (rgb(0x9FD8BE), rgb(0xBFE3A6), rgb(0x7CC9B4), rgb(0xE6EBA0), rgb(0xA6DDB0))
    }
}

/// An SF Symbol on a coloured tile, like System Settings' icons, for the top of
/// a screen. Keep tints to the backdrop's own hues; others clash with it.
struct StepIcon: View {
    let symbol: String
    var tint: Color = OnboardingStyle.green
    var side: CGFloat = 84

    @State private var arrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.235, style: .continuous)
            .fill(tint.gradient)
            .frame(width: side, height: side)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: side * 0.46, weight: .medium))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: arrived)
            }
            .shadow(color: .black.opacity(0.22), radius: 14, y: 7)
            .animation(.easeInOut(duration: 0.25), value: tint)
            .animation(.default, value: symbol)
            .accessibilityHidden(true)
            .task {
                try? await Task.sleep(for: .milliseconds(420))
                arrived = !reduceMotion
            }
    }
}
