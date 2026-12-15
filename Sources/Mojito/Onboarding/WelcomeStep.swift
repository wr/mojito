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

/// One app in the welcome demo, and what gets typed in it. The sentences are
/// in English whatever the language around them.
struct WelcomeScene: Equatable {
    enum App: Equatable {
        case chat(with: String, says: String)
        case note(heading: String, above: [String] = [])
        case mail(to: String, subject: String)
    }

    let act: WelcomeAct
    let app: App
    var prefix: String = ""
    /// Typed after the trigger.
    let query: String
    /// Inserted on commit. Empty for GIFs, which send one instead.
    let result: String
    /// Typed after the result, so the line reads as a finished sentence.
    var suffix: String = ""
    /// Bundled GIFs shown as results (resource names, no extension), so the
    /// demo never touches the network. The first one is the one chosen.
    var tiles: [String] = []

    /// Loops for as long as the welcome screen is open.
    static let script: [WelcomeScene] = [
        WelcomeScene(act: .emoji, app: .chat(with: "Maya", says: "how far away are you?"),
                     prefix: "two minutes ", query: "taxi", result: "🚕"),
        WelcomeScene(act: .symbols, app: .note(heading: "Shortcuts worth learning"),
                     prefix: "Press ", query: "command", result: "⌘", suffix: "K to search"),
        WelcomeScene(act: .gifs, app: .chat(with: "Friday", says: "who's in for tonight?"),
                     query: "sponge", result: "",
                     tiles: ["spongebob-woot", "spongebob-grin", "spongebob-smug",
                             "spongebob-omfg", "spongebob-band", "spongebob-crowd"]),
        WelcomeScene(act: .emoji, app: .mail(to: "Sam", subject: "Thursday"),
                     prefix: "See you soon ", query: "wave", result: "👋", suffix: " same time, same place"),
        WelcomeScene(act: .symbols, app: .note(heading: "Ramen place"),
                     query: "star", result: "★", suffix: "★★★★ get the spicy one"),
        WelcomeScene(act: .emoji, app: .note(heading: "Today", above: ["water the plants"]),
                     prefix: "fix the ", query: "bug", result: "🐛", suffix: " before lunch"),
    ]

    static func gifURL(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "gif")
    }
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
            .padding(.top, 26)

            acts
                .padding(.top, 18)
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

/// A row of apps sliding past, with something typed in each. Results come from
/// the real ranker and are shown in the production `PickerView`.
private struct WelcomeDemo: View {
    @Binding var act: WelcomeAct
    let jump: WelcomeJump?

    /// A window and what has happened in it so far.
    private struct Slot: Identifiable {
        /// Its place in the row.
        let id: Int
        let scene: WelcomeScene
        var line = TypedLine.Content()
        var sent: ChatMessage.Body?
    }

    /// The windows on either side of the current one, plus one more ahead that
    /// is still out of sight, so nothing appears in view.
    @State private var slots: [Slot] = (0...2).map { Slot(id: $0, scene: WelcomeScene.script[$0]) }
    @State private var position = 0
    /// Where the last window's scene is in the script.
    @State private var lastLine = 2
    /// Shared across lines — building a new `@Published`-backed VM and
    /// SwiftUI subscriptions per line would be expensive.
    @StateObject private var pickerViewModel = PickerViewModel()
    @State private var pickerVisible = false
    /// The symbol sweep is slow and blocks whoever touches it first, so it is
    /// built off the main thread and symbol lines wait for it.
    @State private var symbolsReady = false
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private static let spacing = AppWindowLayout.width + 40

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(slots) { slot in
                let current = slot.id == position
                window(slot, current: current)
                    .scaleEffect(current ? 1 : 0.93)
                    .brightness(current ? 0 : colorScheme == .dark ? -0.06 : -0.22)
                    .offset(x: CGFloat(slot.id - position) * Self.spacing)
            }
        }
        .overlayPreferenceValue(ShortcodeAnchor.self) { anchor in
            GeometryReader { proxy in
                if pickerVisible, let anchor { picker(under: proxy[anchor]) }
            }
        }
        .animation(.spring(duration: 0.24, bounce: 0.2), value: pickerVisible)
        .onStage(.welcome)
        .environment(\.layoutDirection, .leftToRight)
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

    // MARK: - Windows

    @ViewBuilder
    private func window(_ slot: Slot, current: Bool) -> some View {
        switch slot.scene.app {
        case .chat(let name, let question):
            AppWindow(title: name) {
                ChatThread(messages: [.theirs(0, question)] + (slot.sent.map { [ChatMessage(id: 1, mine: true, body: $0)] } ?? [])) {
                    TypedLine(content: slot.line, active: current)
                }
            }
        case .note(let heading, let above):
            AppWindow(title: "Notes") {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: heading)
                        .font(.system(size: 20, weight: .bold))
                        .padding(.bottom, 3)
                    ForEach(above, id: \.self) { Text(verbatim: $0).frame(height: 22) }
                    TypedLine(content: slot.line, active: current)
                }
                .font(.system(size: AppWindowLayout.fontSize))
                .padding(.horizontal, 22)
                .padding(.top, 18)
            }
        case .mail(let name, let subject):
            AppWindow(title: subject) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(verbatim: "To:").foregroundStyle(.secondary)
                        Text(verbatim: name)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                    .frame(height: 38)
                    Color.primary.opacity(0.09).frame(height: 1)
                    TypedLine(content: slot.line, active: current).padding(.top, 14)
                }
                .font(.system(size: AppWindowLayout.fontSize))
                .padding(.horizontal, 22)
            }
        }
    }

    /// Stays where the shortcode starts, as the real one does.
    private func picker(under shortcode: CGRect) -> some View {
        Group {
            if act == .gifs {
                WelcomeGifResults(query: String(current.line.shortcode.dropFirst(act.trigger.count)), tiles: current.scene.tiles)
            } else if !pickerViewModel.results.isEmpty {
                PickerView(viewModel: pickerViewModel)
            }
        }
        .environment(\.layoutDirection, layoutDirection)
        .modifier(OnboardingPickerChrome())
        // Narrower for GIFs, so two rows of them fit on the stage.
        .frame(width: act == .gifs ? 236 : PickerLayout.width)
        .offset(x: shortcode.minX - 14, y: shortcode.maxY + 12)
        .transition(.asymmetric(
            insertion: .scale(scale: 0.94, anchor: .topLeading).combined(with: .opacity),
            removal: .opacity
        ))
        .allowsHitTesting(false)
    }

    // MARK: - Moving along the row

    private var current: Slot { slots.first { $0.id == position } ?? slots[0] }

    private func update(_ change: (inout Slot) -> Void) {
        guard let index = slots.firstIndex(where: { $0.id == position }) else { return }
        change(&slots[index])
    }

    private func advance() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.08)) { position += 1 }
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

    private func typingDelay(after character: Character) -> Int {
        Int.random(in: 26...58) + (character == " " ? Int.random(in: 12...32) : 0)
    }

    @MainActor
    private func play() async {
        let scene = current.scene
        act = scene.act
        pickerVisible = false
        pickerViewModel.update(query: "", results: [])

        // The window is still sliding in.
        guard await pause(position == 0 ? 900 : 750) else { return }
        // Never stall the main thread on the symbol sweep.
        while scene.act == .symbols, !symbolsReady {
            guard await pause(100) else { return }
        }

        for character in scene.prefix {
            update { $0.line.before.append(character) }
            guard await pause(typingDelay(after: character)) else { return }
        }
        guard await pause(90) else { return }

        for character in scene.act.trigger {
            update { $0.line.shortcode.append(character) }
            guard await pause(100) else { return }
        }
        pickerVisible = true
        var query = ""
        for character in scene.query {
            query.append(character)
            update { $0.line.shortcode.append(character) }
            if scene.act != .gifs {
                pickerViewModel.update(query: query, results: WelcomeFuzzyCache.shared.results(for: query, act: scene.act))
            }
            guard await pause(Int.random(in: 60...105)) else { return }
        }
        guard await pause(scene.act == .gifs ? 950 : 620) else { return }

        pickerVisible = false
        update {
            $0.line.shortcode = ""
            $0.line.glyph = scene.result
            if let gif = scene.tiles.first { $0.sent = .gif(gif) }
        }
        guard await pause(380) else { return }
        for character in scene.suffix {
            update { $0.line.after.append(character) }
            guard await pause(typingDelay(after: character)) else { return }
        }

        if case .chat = scene.app, !scene.result.isEmpty {
            guard await pause(260) else { return }
            update {
                $0.sent = .text(scene.prefix + scene.result + scene.suffix)
                $0.line = TypedLine.Content()
            }
        }
        guard await pause(scene.act == .gifs ? 2200 : 1700) else { return }
        advance()
    }
}

/// The GIF picker's results, drawn from bundled files so the first screen
/// makes no network request.
private struct WelcomeGifResults: View {
    let query: String
    let tiles: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                Text(query)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 4)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                ForEach(tiles, id: \.self) { tile in
                    WelcomeGifTile(name: tile, selected: tile == tiles.first)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
        }
        .padding(8)
    }
}

private struct WelcomeGifTile: View {
    let name: String
    let selected: Bool

    var body: some View {
        AnimatedGifView(url: WelcomeScene.gifURL(name), cornerRadius: 6)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: selected ? 2 : 0)
            )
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
            useFrequencyBoost: false,
            limit: 5
        )
        cache[key] = r
        return r
    }
}

/// Solid chrome — the production Liquid Glass picker samples through the
/// onboarding window and reads as wrong with nothing meaningful behind it.
private struct OnboardingPickerChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: PickerLayout.cornerRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: PickerLayout.cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: PickerLayout.cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.32), radius: 18, y: 8)
    }
}
