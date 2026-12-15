import SwiftUI

/// Ripples of light that leave the window in a warm glow.
struct WarmPulse: View {
    /// Where the ripples start, from the top left of the window.
    let center: CGPoint
    /// Goes up by one for each pulse. The first one brings the glow.
    let pulses: Int

    @State private var spread: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// From the icon to the far corners, with room for the soft edge.
    private static let reach: CGFloat = 760

    var body: some View {
        ZStack {
            if reduceMotion {
                glow.opacity(spread)
            } else {
                glow.mask { Spread(progress: spread, center: unit, reach: Self.reach) }
                if pulses > 0 {
                    ForEach(0..<3, id: \.self) { index in
                        Ripple(order: index, center: unit, reach: Self.reach, color: tone.ripple)
                    }
                    .id(pulses)
                }
            }
        }
        .frame(width: OnboardingRoot.windowSize.width, height: OnboardingRoot.windowSize.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: pulses) {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.8) : Ripple.travel) {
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
            RadialGradient(colors: [tone.side, tone.side.opacity(0)], center: UnitPoint(x: 1, y: 0.12), startRadius: 0, endRadius: 460)
            RadialGradient(colors: [tone.core, tone.core.opacity(0)], center: unit, startRadius: 30, endRadius: colorScheme == .dark ? 250 : 300)
        }
        .drawingGroup()
    }

    private var tone: (top: Color, bottom: Color, side: Color, core: Color, ripple: Color) {
        func rgb(_ hex: UInt32) -> Color {
            Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        return colorScheme == .dark
            ? (rgb(0x34190F), rgb(0x1D1513), rgb(0x55211C), rgb(0xC26A1C), rgb(0xFFC978))
            : (rgb(0xFFD08A), rgb(0xFFF8EE), rgb(0xFFBC98), rgb(0xFFF0C4), rgb(0xFFFFFF))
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
            stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
            center: center, startRadius: 0, endRadius: radius
        )
        .opacity(min(progress * 12, 1))
    }
}

/// One ring of light on its way out, sharper in front than behind.
private struct Ripple: View {
    static let travel = Animation.timingCurve(0.3, 0.35, 0.45, 1, duration: 2.6)

    let order: Int
    let center: UnitPoint
    let reach: CGFloat
    let color: Color

    @State private var progress: CGFloat = 0

    var body: some View {
        Ring(progress: progress, center: center, reach: reach, color: color, strength: 0.75 - 0.2 * CGFloat(order))
            .onAppear {
                withAnimation(Self.travel.delay(0.3 * Double(order))) { progress = 1 }
            }
    }

    private struct Ring: View, Animatable {
        var progress: CGFloat
        let center: UnitPoint
        let reach: CGFloat
        let color: Color
        let strength: CGFloat

        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            let front = max(progress * reach, 1)
            let trail = min((36 + 90 * progress) / front, 1)
            RadialGradient(
                stops: [
                    .init(color: color.opacity(0), location: 1 - trail),
                    .init(color: color, location: 1 - trail * 0.2),
                    .init(color: color.opacity(0), location: 1),
                ],
                center: center, startRadius: 0, endRadius: front
            )
            .opacity(strength * (1 - progress) * min(progress * 12, 1))
        }
    }
}
