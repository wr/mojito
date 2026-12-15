import SwiftUI

/// Ripples of light that leave the window lit from behind the app icon.
/// `ScreenGlow` takes them on from the window's edge.
struct WindowGlow: View {
    /// Where the ripples start, from the top left of the window.
    let center: CGPoint
    /// How far they go, which is well past the window.
    let reach: CGFloat
    /// Goes up by one for each pulse. The first one brings the glow.
    let pulses: Int

    @State private var spread: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if reduceMotion {
                glow.opacity(spread)
            } else {
                glow.mask { Spread(progress: spread, center: unit, reach: reach) }
                Ripples(pulses: pulses, center: center, reach: reach, color: NSColor(tone.ripple))
            }
        }
        .frame(width: OnboardingRoot.windowSize.width, height: OnboardingRoot.windowSize.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: pulses) {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.8) : RippleView.travel) {
                spread = 1
            }
        }
    }

    private var unit: UnitPoint {
        UnitPoint(x: center.x / OnboardingRoot.windowSize.width, y: center.y / OnboardingRoot.windowSize.height)
    }

    private var glow: some View {
        ZStack {
            LinearGradient(colors: [tone.top, tone.bottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(stops: Self.fade(tone.light), center: unit, startRadius: 0, endRadius: 380)
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(tone.halo)
                .frame(width: 122, height: 122)
                .blur(radius: 32)
                .position(center)
        }
        .drawingGroup()
    }

    /// Eases out at both ends. A straight fade stops at an edge you can see.
    private static func fade(_ color: Color) -> [Gradient.Stop] {
        (0...16).map { step in
            let distance = Double(step) / 16
            return .init(color: color.opacity(pow(cos(distance * .pi / 2), 2)), location: distance)
        }
    }

    /// Greens from the icon and the backdrop. Anything warm clashes with the icon.
    private var tone: (top: Color, bottom: Color, light: Color, halo: Color, ripple: Color) {
        func rgb(_ hex: UInt32) -> Color {
            Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        return colorScheme == .dark
            ? (rgb(0x12302A), rgb(0x0C1715), rgb(0x2FA66A).opacity(0.42), rgb(0x7BE32B).opacity(0.4), rgb(0xB6F09A))
            : (rgb(0xA4DDB8), rgb(0xF2FAF1), rgb(0xF1FFD6).opacity(0.9), rgb(0xD2F78E).opacity(0.7), rgb(0xFFFFFF))
    }
}

/// A soft-edged disc that grows from a point until it covers everything.
private struct Spread: View, Animatable {
    var progress: CGFloat
    let center: UnitPoint
    let reach: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let radius = max(progress * reach, 1)
        RadialGradient(
            stops: [.init(color: .black, location: 0), .init(color: .black, location: max(1 - RippleView.front(at: progress) / max(progress, 0.001), 0)), .init(color: .clear, location: 1)],
            center: center, startRadius: 0, endRadius: radius
        )
        .opacity(min(progress * 12, 1))
    }
}
