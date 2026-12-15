import SwiftUI

/// Colours, motion and surfaces shared by the onboarding screens.
enum OnboardingStyle {
    /// For buttons and badges with white on top.
    static let green = Color(.sRGB, red: 0.07, green: 0.52, blue: 0.28)
    /// The backdrop's other two hues, for telling the kinds of shortcut apart.
    static let yellow = Color(.sRGB, red: 0.95, green: 0.66, blue: 0.05)
    static let teal = Color(.sRGB, red: 0.05, green: 0.50, blue: 0.53)
    /// For green text, which needs to be lighter on a dark window.
    static let greenText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.52, green: 0.90, blue: 0.46, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.47, blue: 0.25, alpha: 1)
    })

    static func title(_ size: CGFloat = 26) -> Font { .system(size: size, weight: .bold, design: .rounded) }
}

// MARK: - Motion

private struct OutOfFocus: ViewModifier {
    let active: Bool
    var drop: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? 10 : 0)
            .opacity(active ? 0 : 1)
            .offset(y: active ? drop : 0)
    }
}

extension AnyTransition {
    /// The old screen goes out of focus quickly, then the new one comes in.
    static func focus(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity.animation(.easeInOut(duration: 0.2)) }
        return .asymmetric(
            insertion: .opacity.animation(.linear(duration: 0.01).delay(0.14)),
            removal: .modifier(active: OutOfFocus(active: true), identity: OutOfFocus(active: false))
                .animation(.easeIn(duration: 0.16))
        )
    }
}

private struct Entrance: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    func body(content: Content) -> some View {
        content
            .modifier(OutOfFocus(active: !arrived && !reduceMotion, drop: 14))
            .onAppear {
                withAnimation(.spring(duration: 0.6, bounce: 0.18).delay(0.16 + Double(order) * 0.07)) {
                    arrived = true
                }
            }
    }
}

extension View {
    /// Brings a piece of a screen into focus; a higher `order` arrives later.
    func entrance(_ order: Int) -> some View { modifier(Entrance(order: order)) }

    /// The hand cursor over something clickable that doesn't look like a button.
    @ViewBuilder
    func pointingHand() -> some View {
        if #available(macOS 15.0, *) {
            pointerStyle(.link)
        } else {
            onHover { inside in
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
    }
}

// MARK: - Surfaces

/// Title and one or two lines under the stage.
struct OnboardingCopy: View {
    let title: Text
    let subtitle: Text
    var size: CGFloat = 26

    var body: some View {
        VStack(spacing: 7) {
            title
                .font(OnboardingStyle.title(size))
                // Longer translations shrink to fit rather than truncate.
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .accessibilityAddTraits(.isHeader)
                .entrance(0)
            subtitle
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .entrance(1)
        }
        .frame(maxWidth: 480)
    }
}

/// Rows in one rounded group, divided by hairlines.
struct OnboardingGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
}

struct OnboardingRow<Content: View>: View {
    var isLast = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 46)
            .overlay(alignment: .bottom) {
                if !isLast { Divider().padding(.leading, 14) }
            }
    }
}
