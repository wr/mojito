import SwiftUI

/// What the welcome demo is showing. Uses the default triggers: this screen
/// comes before the one where they can be changed.
enum WelcomeAct: Int, CaseIterable {
    case emoji, symbols, gifs

    var trigger: String {
        switch self {
        case .emoji:   return TriggerConfig.default.emoji.open
        case .symbols: return TriggerConfig.default.symbols.open
        case .gifs:    return TriggerConfig.default.gif.open
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .emoji:   return "Emoji"
        case .symbols: return "Symbols"
        case .gifs:    return "GIFs"
        }
    }
}

/// One app in the welcome demo, and what gets typed in it.
struct WelcomeScene: Equatable {
    let act: WelcomeAct
    let app: DemoApp
    var prefix: String = ""
    /// Typed after the trigger.
    let query: String
    /// Inserted on commit. Empty for GIFs, which are pasted instead.
    let result: String
    /// Typed after the result, so the line reads as a finished sentence.
    var suffix: String = ""

    /// Loops for as long as the welcome screen is open.
    static let script: [WelcomeScene] = [
        WelcomeScene(act: .emoji, app: .messages, prefix: "two minutes ", query: "taxi", result: "🚕"),
        WelcomeScene(act: .symbols, app: .notes, prefix: "Press ", query: "command", result: "⌘", suffix: "K to search"),
        WelcomeScene(act: .gifs, app: .team, query: "sponge", result: ""),
        WelcomeScene(act: .emoji, app: .mail, prefix: "See you soon ", query: "wave", result: "👋"),
    ]
}

struct WelcomeStep: View {
    @State private var act: WelcomeAct = .emoji
    /// Set by a click on a label; the demo moves on to that part.
    @State private var jump: WelcomeJump?

    var body: some View {
        VStack(spacing: 0) {
            WelcomeDemo(act: $act, jump: jump)
                .entrance(0)

            OnboardingCopy(
                title: Text("Welcome to \(AppInfo.displayName)"),
                subtitle: Text("Emoji, symbols and GIFs in any text field on your Mac."),
                size: 30
            )
            .padding(.top, 24)

            acts
                .padding(.top, 16)
                .entrance(2)
        }
    }

    private var acts: some View {
        HStack(spacing: 4) {
            ForEach(WelcomeAct.allCases, id: \.self) { item in
                Button {
                    jump = WelcomeJump(act: item)
                } label: {
                    HStack(spacing: 6) {
                        Text(item.label)
                        Text(verbatim: item.trigger)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .opacity(0.75)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .foregroundStyle(item == act ? OnboardingStyle.greenText : Color.secondary)
                    .background(Capsule().fill(OnboardingStyle.greenText.opacity(item == act ? 0.13 : 0)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .pointingHand()
                .accessibilityAddTraits(item == act ? .isSelected : [])
            }
        }
        .animation(.easeInOut(duration: 0.2), value: act)
    }
}

/// A request to play one part of the demo. A fresh value each click, so
/// clicking the part that is already playing moves to another app and plays it
/// again.
struct WelcomeJump: Equatable {
    let act: WelcomeAct
    let id = UUID()
}

/// A row of apps sliding past, with something typed in each. Mojito's part runs
/// on its own ranker and pickers, opens them after as many letters, and swaps
/// the text at once, as in real use.
private struct WelcomeDemo: View {
    @Binding var act: WelcomeAct
    let jump: WelcomeJump?

    /// A window and what has happened in it so far.
    private struct Slot: Identifiable {
        /// Its place in the row.
        let id: Int
        let scene: WelcomeScene
        var content = DemoContent()
    }

    /// The windows on either side of the current one, plus one more ahead that
    /// is still out of sight, so nothing appears in view.
    @State private var slots: [Slot] = (0...2).map { Slot(id: $0, scene: WelcomeScene.script[$0]) }
    @State private var position = 0
    /// Where the last window's scene is in the script.
    @State private var lastLine = 2
    @State private var picker: DemoPicker.Kind?
    @StateObject private var list = PickerViewModel()
    @StateObject private var gifs = GifPickerViewModel(searcher: BundledGifs())
    /// The symbol sweep is slow and blocks whoever touches it first, so it is
    /// built off the main thread and symbol lines wait for it.
    @State private var symbolsReady = false
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spacing = DemoLayout.window.width + 26

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(slots) { slot in
                DemoAppWindow(app: slot.scene.app, content: slot.content, active: slot.id == position)
                    // Its text doesn't animate, so it has to be carried along.
                    .geometryGroup()
                    .offset(x: CGFloat(slot.id - position) * Self.spacing)
            }
        }
        .padding(.top, DemoLayout.top)
        .frame(width: OnboardingStage.size.width, height: OnboardingStage.size.height, alignment: .top)
        .overlayPreferenceValue(CaretAnchor.self) { anchor in
            GeometryReader { proxy in
                if let picker, let anchor {
                    DemoPicker(caret: proxy[anchor], kind: picker, list: list, gifs: gifs)
                        .environment(\.layoutDirection, layoutDirection)
                }
            }
            .transaction { $0.animation = nil }
        }
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            await Task.detached(priority: .utility) { _ = SymbolsDatabase.byHexcode }.value
            symbolsReady = true
        }
        .task(id: position) { await play() }
        .onChange(of: jump) { _, new in
            guard let new else { return }
            skip(to: new.act)
        }
    }

    // MARK: - Moving along the row

    private func update(_ change: (inout DemoContent) -> Void) {
        guard let index = slots.firstIndex(where: { $0.id == position }) else { return }
        change(&slots[index].content)
    }

    private func advance() {
        picker = nil
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.75)) { position += 1 }
        slots.removeAll { $0.id < position - 1 }
        lastLine = (lastLine + 1) % WelcomeScene.script.count
        slots.append(Slot(id: position + 2, scene: WelcomeScene.script[lastLine]))
    }

    /// Puts that part in the next window, and the script's next line after it.
    private func skip(to act: WelcomeAct) {
        let script = WelcomeScene.script
        guard let line = script.firstIndex(where: { $0.act == act }) else { return }
        slots.removeAll { $0.id > position }
        slots.append(Slot(id: position + 1, scene: script[line]))
        lastLine = (line + 1) % script.count
        slots.append(Slot(id: position + 2, scene: script[lastLine]))
        advance()
    }

    // MARK: - Typing

    /// Sleeps, and reports whether the line should keep going. A click on a
    /// label cancels the running line, and a cancelled sleep returns at once,
    /// so every step has to check before touching state again.
    private func pause(_ milliseconds: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(milliseconds))
        return !Task.isCancelled
    }

    private func type(_ text: String, then typed: (Int) -> Void = { _ in }) async -> Bool {
        for (index, character) in text.enumerated() {
            update { $0.text.append(character) }
            typed(index + 1)
            guard await pause(Int.random(in: 55...115) + (character == " " ? 35 : 0)) else { return false }
        }
        return true
    }

    @MainActor
    private func play() async {
        guard let scene = slots.first(where: { $0.id == position })?.scene else { return }
        act = scene.act
        picker = nil
        list.reset()
        gifs.reset()

        // The window is still sliding in.
        guard await pause(position == 0 ? 900 : 1000) else { return }
        // Never stall the main thread on the symbol sweep.
        while scene.act == .symbols, !symbolsReady {
            guard await pause(100) else { return }
        }

        guard await type(scene.prefix), await pause(120) else { return }
        if scene.act == .gifs {
            guard await pickGif(scene) else { return }
        } else {
            guard await pickGlyph(scene) else { return }
        }
        guard await pause(1900) else { return }
        advance()
    }

    private func pickGlyph(_ scene: WelcomeScene) async -> Bool {
        guard await type(scene.act.trigger) else { return false }
        let opensAfter = scene.act == .symbols ? 1 : 2
        guard await type(scene.query, then: { count in
            guard count >= opensAfter else { return }
            let query = String(scene.query.prefix(count))
            list.update(query: query, results: WelcomeFuzzyCache.shared.results(for: query, act: scene.act))
            picker = .list
        }) else { return false }
        guard await pause(650) else { return false }

        // Return: the picker goes and the shortcode is replaced.
        let glyph = list.topResult?.emoji.tonedGlyph ?? scene.result
        picker = nil
        update { $0.text = scene.prefix + glyph }
        guard await pause(420), await type(scene.suffix) else { return false }

        if scene.app == .messages {
            guard await pause(480) else { return false }
            update {
                $0.sent = .text($0.text)
                $0.text = ""
            }
        }
        return true
    }

    private func pickGif(_ scene: WelcomeScene) async -> Bool {
        guard await type(scene.act.trigger) else { return false }
        picker = .gifs
        guard await pause(350) else { return false }
        guard await type(scene.query, then: { gifs.query = String(scene.query.prefix($0)) }) else { return false }
        // Searches once typing stops, then the thumbnails load.
        guard await pause(1500) else { return false }

        // Return: the picker goes, then the GIF is pasted once it's downloaded.
        let chosen = gifs.selectedAsset()?.id ?? BundledGifs.names[0]
        picker = nil
        guard await pause(260) else { return false }
        update {
            $0.text = ""
            $0.attachment = chosen
        }
        guard await pause(800) else { return false }
        update {
            $0.attachment = nil
            $0.sent = .gif(chosen)
        }
        return true
    }
}

@MainActor
private final class WelcomeFuzzyCache {
    static let shared = WelcomeFuzzyCache()
    private var cache: [String: [ScoredEmoji]] = [:]

    func results(for query: String, act: WelcomeAct) -> [ScoredEmoji] {
        let key = "\(act.rawValue):\(query)"
        if let hit = cache[key] { return hit }
        let r = FuzzyMatcher.search(
            query: query,
            in: EmojiDatabase.shared,
            usage: [:],
            corpus: act == .symbols ? .symbolsOnly : .emojiOnly,
            useFrequencyBoost: false
        )
        cache[key] = r
        return r
    }
}
