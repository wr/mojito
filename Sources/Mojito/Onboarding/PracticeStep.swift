import SwiftUI

/// A chat to answer with a shortcode, in a real field with the real picker.
struct PracticeStep: View {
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
    @State private var reply: String?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var round: Round? { rounds.indices.contains(index) ? rounds[index] : nil }

    var body: some View {
        VStack(spacing: 0) {
            AppWindow(title: "Maya") {
                ChatThread(messages: messages) {
                    TextField(text: $text, prompt: reply == nil ? round.map { Text(verbatim: $0.shortcode) } : nil) { EmptyView() }
                        .textFieldStyle(.plain)
                        .tint(OnboardingStyle.greenText)
                        .focused($focused)
                        .accessibilityLabel(title)
                }
            }
            .onStage(.practice)
            .entrance(0)

            OnboardingCopy(title: title, subtitle: subtitle, size: 28)
                .id(index)
                .transition(.focus(reduceMotion: reduceMotion))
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

    /// Only the latest question stays, so the field is always high enough for
    /// the picker to open without covering the instructions.
    private var messages: [ChatMessage] {
        let asked = min(index, max(rounds.count - 1, 0))
        let question = rounds.indices.contains(asked) && rounds[asked].isSymbol
            ? "how was the ramen place?" : "we got the apartment!!"
        return [.theirs(asked * 2, question)] + (reply.map { [.mine(asked * 2 + 1, $0)] } ?? [])
    }

    /// Anything Mojito put in the field counts, whichever one was picked.
    private func check(_ text: String) {
        let count = Self.insertedGlyphs(in: text).count
        defer { inserted = count }
        guard count > inserted, reply == nil, index < rounds.count else { return }
        // Long enough to see it land before it's sent.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            reply = self.text.trimmingCharacters(in: .whitespaces)
            self.text = ""
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            withAnimation { index += 1 }
            if index >= rounds.count { finished = true } else { reply = nil }
        }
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
