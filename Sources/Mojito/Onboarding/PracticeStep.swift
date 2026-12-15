import SwiftUI

/// A real field, with the real picker, to try a shortcode in.
struct PracticeStep: View {
    let scene: SodaScene
    @Binding var finished: Bool

    /// One thing to type, using the triggers the user has now.
    struct Round: Equatable {
        let shortcode: String
        let isSymbol: Bool

        static func all(_ config: TriggerConfig) -> [Round] {
            var rounds: [Round] = []
            if config.emoji.enabled { rounds.append(Round(shortcode: config.emoji.open + "tada", isSymbol: false)) }
            if config.symbols.enabled, !config.symbolsFollowEmoji {
                rounds.append(Round(shortcode: config.symbols.open + "star", isSymbol: true))
            }
            return rounds
        }
    }

    @State private var rounds = Round.all(TriggerConfigStore.load())
    @State private var index = 0
    @State private var text = ""
    @State private var inserted = 0
    @FocusState private var focused: Bool
    @Environment(\.layoutDirection) private var layoutDirection

    private var round: Round? { rounds.indices.contains(index) ? rounds[index] : nil }

    var body: some View {
        VStack(spacing: 0) {
            VStack {
                StageField {
                    TextField(text: $text, prompt: round.map { Text(verbatim: $0.shortcode) }) { EmptyView() }
                        .textFieldStyle(.plain)
                        .font(.system(size: 21))
                        .tint(OnboardingStyle.greenText)
                        .focused($focused)
                        .accessibilityLabel(title)
                        .padding(.horizontal, 21)
                        .frame(width: StageField<EmptyView>.width, height: StageField<EmptyView>.height)
                }
                .padding(.top, StageField<EmptyView>.top)
                Spacer(minLength: 0)
            }
            .frame(height: OnboardingStep.practice.stageHeight)
            .entrance(0)

            OnboardingCopy(title: title, subtitle: subtitle, size: 28)
                .id(index)
                .transition(.focus(reduceMotion: scene.reduceMotion))
                .padding(.top, 34)
        }
        .onAppear {
            // Bring the engine live so the field actually expands shortcuts —
            // it isn't started until onboarding finishes otherwise.
            NotificationCenter.default.post(name: .mojitoShouldStartEngine, object: nil)
            if rounds.isEmpty { finished = true }
            // Focus once the screen has settled.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focused = true }
        }
        .onChange(of: text) { _, new in check(new) }
    }

    private var title: Text {
        guard let round else { return Text("That's all there is to it") }
        let shortcode = Text(verbatim: round.shortcode).foregroundStyle(OnboardingStyle.greenText)
        return index == 0 ? Text("Type \(shortcode)") : Text("Now type \(shortcode)")
    }

    private var subtitle: Text {
        guard let round else { return Text("It works the same way in your other apps.") }
        return round.isSymbol
            ? Text("Symbols like ★ ✓ ÷ ©.")
            : Text("Suggestions appear as you type. Press Return to insert one.")
    }

    /// Anything Mojito put in the field counts, whichever one was picked.
    private func check(_ text: String) {
        let glyphs = Self.insertedGlyphs(in: text)
        defer { inserted = glyphs.count }
        guard glyphs.count > inserted, let glyph = glyphs.last else { return }
        scene.celebrate(String(glyph), from: caret(after: text), count: 9)
        guard index < rounds.count else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation { index += 1 }
            if index >= rounds.count {
                finished = true
            } else {
                // Keep what they made, with room to type the next one.
                self.text += " "
            }
        }
    }

    /// Roughly where the last character sits on the stage.
    private func caret(after text: String) -> CGPoint {
        let field = StageField<EmptyView>.self
        let typed = (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 21)]).width
        let inset = min(21 + typed - 12, field.width - 21)
        let leading = (SodaScene.size.width - field.width) / 2
        return CGPoint(
            x: layoutDirection == .leftToRight ? leading + inset : SodaScene.size.width - leading - inset,
            y: field.top + field.height / 2
        )
    }

    /// Emoji and symbols, as opposed to what people type themselves.
    static func insertedGlyphs(in text: String) -> [Character] {
        text.filter { character in
            guard let scalar = character.unicodeScalars.first, !scalar.isASCII else {
                // Keycaps and the like start with an ASCII digit.
                return character.unicodeScalars.count > 1 && character.unicodeScalars.contains { !$0.isASCII }
            }
            return !character.isLetter && !character.isNumber && !character.isWhitespace && !character.isPunctuation
        }
    }
}
