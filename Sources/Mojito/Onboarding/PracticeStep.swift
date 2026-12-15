import SwiftUI

/// A real field, with the real picker, to try a shortcode in.
struct PracticeStep: View {
    /// What to type, trigger included.
    let shortcode: String
    let forSymbols: Bool
    let isFirst: Bool
    /// Whether to say that's all, once it's done.
    let isLast: Bool
    let landed: () -> Void

    @State private var text = ""
    @State private var done = false
    @State private var concluded = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 26) {
                StepIcon(symbol: done ? "checkmark" : "keyboard.fill",
                         tint: done ? OnboardingStyle.green : .gray, side: 64)
                TextField(text: $text, prompt: Text(verbatim: shortcode)) { EmptyView() }
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .tint(OnboardingStyle.greenText)
                    .focused($focused)
                    .accessibilityLabel(title)
                    .padding(.horizontal, 18)
                    .frame(width: 420, height: 52)
                    .background(Color(nsColor: .textBackgroundColor), in: field)
                    .overlay(field.strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                Spacer(minLength: 0)
            }
            // High enough for the picker to open without covering the title.
            .padding(.top, 34)
            .frame(height: OnboardingStep.practiceEmoji.stageHeight)
            .entrance(0)

            OnboardingCopy(title: title, subtitle: subtitle, size: 28)
                .id(concluded)
                .transition(.focus(reduceMotion: reduceMotion))
                .padding(.top, 34)
        }
        .onAppear {
            // Bring the engine live so the field actually expands shortcuts —
            // it isn't started until onboarding finishes otherwise.
            NotificationCenter.default.post(name: .mojitoShouldStartEngine, object: nil)
            // Focus once the screen has settled.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focused = true }
        }
        .onChange(of: text) { _, new in check(new) }
    }

    private var field: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    private var title: Text {
        if concluded { return Text("That's all there is to it") }
        let shortcode = Text(verbatim: shortcode).foregroundStyle(OnboardingStyle.greenText)
        return isFirst ? Text("Type \(shortcode)") : Text("Now type \(shortcode)")
    }

    private var subtitle: Text {
        if concluded { return Text("It works the same way in your other apps.") }
        return forSymbols
            ? Text("Symbols like ★ ✓ ÷ ©.")
            : Text("Suggestions appear as you type. Press Return to insert one.")
    }

    /// Anything Mojito put in the field counts, whichever one was picked.
    private func check(_ text: String) {
        guard !done, !Self.insertedGlyphs(in: text).isEmpty else { return }
        done = true
        landed()
        guard isLast else { return }
        withAnimation(.easeInOut(duration: 0.35).delay(0.8)) { concluded = true }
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
