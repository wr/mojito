import SwiftUI

/// A stand-in for one of the user's other apps, on the desktop stage. A short
/// stage cuts off the bottom of it.
struct AppWindow<Content: View>: View {
    var title = ""
    var width: CGFloat = AppWindowLayout.width
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Color.primary.opacity(0.16)).frame(width: 10, height: 10)
                    }
                    Spacer()
                }
                Text(verbatim: title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(height: AppWindowLayout.barHeight)
            .background(Color.primary.opacity(0.04))
            .overlay(alignment: .bottom) { Color.primary.opacity(0.09).frame(height: 1) }

            content
            Spacer(minLength: 0)
        }
        .frame(width: width, height: AppWindowLayout.height, alignment: .topLeading)
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.34), radius: 20, y: 10)
        .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }
}

enum AppWindowLayout {
    static let width: CGFloat = 400
    static let height: CGFloat = 264
    /// From the top of the stage.
    static let top: CGFloat = 42
    static let barHeight: CGFloat = 32
    static let fontSize: CGFloat = 15
}

extension View {
    /// Puts windows on the stage, cutting them off at its bottom edge.
    func onStage(_ step: OnboardingStep) -> some View {
        padding(.top, AppWindowLayout.top)
            .frame(width: DesktopStage.size.width, height: step.stageHeight, alignment: .top)
            .clipped()
    }
}

// MARK: - Chat

struct ChatMessage: Identifiable, Equatable {
    enum Body: Equatable {
        case text(String)
        /// A bundled GIF, by resource name.
        case gif(String)
    }

    let id: Int
    let mine: Bool
    let body: Body

    static func theirs(_ id: Int, _ text: String) -> ChatMessage { ChatMessage(id: id, mine: false, body: .text(text)) }
    static func mine(_ id: Int, _ text: String) -> ChatMessage { ChatMessage(id: id, mine: true, body: .text(text)) }
}

/// Messages with whatever the user is typing underneath.
struct ChatThread<Field: View>: View {
    let messages: [ChatMessage]
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(messages) { message in
                ChatBubble(message: message)
                    .frame(maxWidth: .infinity, alignment: message.mine ? .trailing : .leading)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.6, anchor: message.mine ? .bottomTrailing : .bottomLeading)
                            .combined(with: .opacity),
                        removal: .opacity
                    ))
            }
            field
                .font(.system(size: AppWindowLayout.fontSize))
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.16), lineWidth: 1))
                .padding(.top, 2)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .animation(.spring(duration: 0.42, bounce: 0.26), value: messages)
    }
}

struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        switch message.body {
        case .text(let text):
            Text(verbatim: text)
                .font(.system(size: AppWindowLayout.fontSize))
                .foregroundStyle(message.mine ? .white : .primary)
                .padding(.horizontal, 13)
                .frame(minHeight: 32)
                .background(
                    message.mine ? AnyShapeStyle(OnboardingStyle.green) : AnyShapeStyle(Color.primary.opacity(0.08)),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
        case .gif(let name):
            AnimatedGifView(url: WelcomeScene.gifURL(name), cornerRadius: 14)
                .frame(width: 124, height: 124)
        }
    }
}

// MARK: - Typing

/// A line as it's typed: a shortcode, then the glyph that takes its place.
struct TypedLine: View {
    struct Content: Equatable {
        var before = ""
        var shortcode = ""
        var glyph = ""
        var after = ""
    }

    let content: Content
    /// Shows the insertion point.
    var active = true

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: content.before)
            if !content.shortcode.isEmpty {
                Text(verbatim: content.shortcode)
                    .anchorPreference(key: ShortcodeAnchor.self, value: .bounds) { active ? $0 : nil }
                    .transition(.identity)
            }
            if !content.glyph.isEmpty {
                Text(verbatim: content.glyph)
                    .transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity), removal: .identity))
            }
            Text(verbatim: content.after)
            if active { InsertionPoint().padding(.leading, 1) }
        }
        .lineLimit(1)
        .fixedSize()
        .frame(height: 22)
        .animation(.spring(duration: 0.4, bounce: 0.5), value: content.glyph)
    }
}

/// Where the shortcode being typed is, in the active line.
struct ShortcodeAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

struct InsertionPoint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.53)) { context in
            let on = Int(context.date.timeIntervalSinceReferenceDate / 0.53).isMultiple(of: 2)
            Capsule()
                .fill(OnboardingStyle.greenText)
                .frame(width: 2, height: 20)
                .opacity(on || reduceMotion ? 1 : 0)
        }
    }
}
