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

/// One line of the welcome demo.
struct WelcomeScene: Equatable {
    let act: WelcomeAct
    let prefix: String
    /// Typed after the trigger.
    let query: String
    /// Inserted on commit. Empty for GIFs, which show a tile instead.
    let result: String
    /// Typed after the result, so the line reads as a finished sentence.
    var suffix: String = ""
    /// Bundled GIFs shown as results (resource names, no extension), so the
    /// demo never touches the network. The first one is the one chosen.
    var tiles: [String] = []

    /// Loops for as long as the welcome screen is open.
    static let script: [WelcomeScene] = [
        WelcomeScene(act: .emoji,   prefix: "Just shipped a new app ", query: "rocket",  result: "🚀", suffix: " and it works"),
        WelcomeScene(act: .symbols, prefix: "Press ",                  query: "command", result: "⌘", suffix: "K to search"),
        WelcomeScene(act: .gifs,    prefix: "so ready for tonight ",   query: "sponge",  result: "",
                     tiles: ["spongebob-woot", "spongebob-grin", "spongebob-smug",
                             "spongebob-omfg", "spongebob-band", "spongebob-crowd"]),
        WelcomeScene(act: .emoji,   prefix: "see you soon ",           query: "wave",    result: "👋", suffix: " same time tomorrow"),
        WelcomeScene(act: .symbols, prefix: "Rated ",                  query: "star",    result: "★", suffix: "★★★★ would type again"),
        WelcomeScene(act: .emoji,   prefix: "fix the ",                query: "bug",     result: "🐛", suffix: " before lunch"),
    ]

    static func gifURL(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "gif")
    }
}

struct WelcomeStep: View {
    let scene: SodaScene

    @State private var act: WelcomeAct = .emoji
    /// Set by a click on a label; the demo jumps to that part.
    @State private var jump: WelcomeJump?

    var body: some View {
        VStack(spacing: 0) {
            WelcomeDemo(scene: scene, act: $act, jump: jump)
                .frame(height: OnboardingStep.welcome.stageHeight, alignment: .top)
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
/// clicking the part that is already playing restarts it.
struct WelcomeJump: Equatable {
    let act: WelcomeAct
    let id = UUID()
}

/// Real `NSTextView` + the production `PickerView` so the demo renders
/// through the same pipeline as the real app. State changes poke the
/// NSTextView programmatically.
private struct WelcomeDemo: View {
    let scene: SodaScene
    @Binding var act: WelcomeAct
    let jump: WelcomeJump?

    private let script = WelcomeScene.script

    @State private var sceneIndex: Int = 0
    /// Bumped to (re)start the line at `sceneIndex`, including the same one.
    @State private var run: Int = 0
    /// Visible text excluding the typed trigger and query.
    @State private var committedText: String = ""
    @State private var queryText: String = ""
    /// Non-nil triggers the replace-and-hold step.
    @State private var pendingCommit: String? = nil
    /// Shared across lines — building a new `@Published`-backed VM and
    /// SwiftUI subscriptions per line would be expensive.
    @StateObject private var pickerViewModel = PickerViewModel()
    @State private var pickerVisible: Bool = false
    @State private var gifTileVisible: Bool = false
    /// In the field's coordinates.
    @State private var caretRect: CGRect = .zero
    /// The symbol sweep is slow and blocks whoever touches it first, so it is
    /// built off the main thread and symbol lines wait for it.
    @State private var symbolsReady: Bool = false
    @Environment(\.layoutDirection) private var layoutDirection

    private var line: WelcomeScene { script[sceneIndex] }
    private static let gifSide: CGFloat = 112
    private static let pickerWidth = PickerLayout.width

    private var fieldHeight: CGFloat {
        gifTileVisible ? StageField<EmptyView>.height + Self.gifSide + 14 : StageField<EmptyView>.height
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            StageField {
                ZStack(alignment: .topLeading) {
                    DemoTextView(
                        committedText: committedText,
                        queryText: queryText,
                        commitEmoji: pendingCommit,
                        caretRect: $caretRect
                    )
                    .frame(height: StageField<EmptyView>.height)

                    if gifTileVisible, let tile = line.tiles.first {
                        WelcomeGifTile(name: tile, selected: false)
                            .frame(width: Self.gifSide, height: Self.gifSide)
                            .offset(x: 20, y: StageField<EmptyView>.height - 4)
                            .transition(.scale(scale: 0.6, anchor: .topLeading).combined(with: .opacity))
                    }
                }
                .frame(width: StageField<EmptyView>.width, height: fieldHeight, alignment: .topLeading)
            }

            if pickerVisible {
                Group {
                    if line.act == .gifs {
                        WelcomeGifResults(query: String(queryText.dropFirst(line.act.trigger.count)), tiles: line.tiles)
                    } else if !pickerViewModel.results.isEmpty {
                        PickerView(viewModel: pickerViewModel)
                    }
                }
                .environment(\.layoutDirection, layoutDirection)
                .modifier(OnboardingPickerChrome())
                .frame(width: Self.pickerWidth)
                .offset(
                    x: max(8, min(caretRect.minX - 26, StageField<EmptyView>.width - Self.pickerWidth - 8)),
                    y: StageField<EmptyView>.height + 6
                )
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.94, anchor: .topLeading).combined(with: .opacity),
                    removal: .opacity
                ))
                .allowsHitTesting(false)
            }
        }
        .padding(.top, StageField<EmptyView>.top)
        .animation(.spring(duration: 0.24, bounce: 0.2), value: pickerVisible)
        .animation(.spring(duration: 0.38, bounce: 0.24), value: gifTileVisible)
        // The sentences are in English whatever the language around them.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
        .task {
            await Task.detached(priority: .utility) { _ = SymbolsDatabase.byHexcode }.value
            symbolsReady = true
        }
        .task(id: run) { await runLine() }
        .onChange(of: jump) { _, new in
            guard let new, let index = script.firstIndex(where: { $0.act == new.act }) else { return }
            sceneIndex = index
            run += 1
        }
    }

    /// The caret, in the stage's coordinates.
    private var caretOnStage: CGPoint {
        CGPoint(x: (SodaScene.size.width - StageField<EmptyView>.width) / 2 + caretRect.midX,
                y: StageField<EmptyView>.top + caretRect.midY)
    }

    // MARK: - Animation loop

    /// Sleeps, and reports whether the line should keep going. A click on a
    /// label cancels the running line, and a cancelled sleep returns at once,
    /// so every step has to check before touching state again.
    private func pause(_ milliseconds: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(milliseconds))
        return !Task.isCancelled
    }

    private func typingDelay(after character: Character) -> Int {
        Int.random(in: 22...55) + (character == " " ? Int.random(in: 12...32) : 0)
    }

    @MainActor
    private func runLine() async {
        // Never stall the main thread on the symbol sweep: wait if this part
        // was asked for, otherwise skip it.
        if line.act == .symbols && !symbolsReady {
            guard jump?.act == .symbols else {
                advance()
                return
            }
            while !symbolsReady {
                guard await pause(100) else { return }
            }
        }

        let line = line
        act = line.act
        committedText = ""
        queryText = ""
        pendingCommit = nil
        pickerVisible = false
        gifTileVisible = false
        pickerViewModel.update(query: "", results: [])

        guard await pause(260) else { return }

        let prefixChars = Array(line.prefix)
        for i in 1...prefixChars.count {
            committedText = String(prefixChars.prefix(i))
            guard await pause(typingDelay(after: prefixChars[i - 1])) else { return }
        }

        guard await pause(80) else { return }

        let trigger = line.act.trigger
        for i in 1...trigger.count {
            queryText = String(trigger.prefix(i))
            guard await pause(90) else { return }
        }

        pickerVisible = true
        let queryChars = Array(line.query)
        for i in 1...queryChars.count {
            let q = String(queryChars.prefix(i))
            queryText = trigger + q
            if line.act != .gifs {
                pickerViewModel.update(query: q, results: WelcomeFuzzyCache.shared.results(for: q, act: line.act))
            }
            guard await pause(Int.random(in: 50...95)) else { return }
        }

        guard await pause(line.act == .gifs ? 800 : 520) else { return }

        pendingCommit = line.result
        queryText = ""
        committedText = line.prefix + line.result
        pickerVisible = false
        gifTileVisible = line.act == .gifs
        if !line.result.isEmpty { scene.celebrate(line.result, from: caretOnStage) }

        if !line.suffix.isEmpty {
            guard await pause(320) else { return }
            let suffixChars = Array(line.suffix)
            for i in 1...suffixChars.count {
                committedText = line.prefix + line.result + String(suffixChars.prefix(i))
                guard await pause(typingDelay(after: suffixChars[i - 1])) else { return }
            }
        }

        guard await pause(line.act == .gifs ? 2200 : 1500) else { return }
        advance()
    }

    private func advance() {
        sceneIndex = (sceneIndex + 1) % script.count
        run += 1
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

/// `NSTextView` so caret blink, font metrics, and emoji presentation are
/// the OS's job. Caret rect is read back on every update so the SwiftUI
/// picker overlay can anchor to it.
private struct DemoTextView: NSViewRepresentable {
    let committedText: String
    let queryText: String
    let commitEmoji: String?
    @Binding var caretRect: CGRect

    private static let font = NSFont.systemFont(ofSize: 21)

    final class Coordinator {
        var lastRenderedText: String = ""
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> Container {
        // Editable + first-responder for the native caret blink;
        // `NoTypingTextView` eats key events so users can't disrupt the demo.
        let textView = NoTypingTextView()
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 16, height: 17)
        textView.font = Self.font
        textView.textColor = .labelColor
        textView.insertionPointColor = NSColor(OnboardingStyle.greenText)
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isRichText = false
        textView.allowsUndo = false
        textView.baseWritingDirection = .leftToRight
        textView.alignment = .left

        let container = Container(textView: textView)
        container.translatesAutoresizingMaskIntoConstraints = false

        textView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(textView)
        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            textView.topAnchor.constraint(equalTo: container.topAnchor),
            textView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        // Deferred because the window may not be set on first call.
        DispatchQueue.main.async {
            container.window?.makeFirstResponder(textView)
        }
        return container
    }

    func updateNSView(_ container: Container, context: Context) {
        let textView = container.textView
        let combined = committedText + queryText
        let full = commitEmoji != nil ? committedText : combined
        let coord = context.coordinator

        // Without this guard, every parent re-render (incl. our own
        // caretRect writeback) queues another rect query and balloons
        // layout caches.
        if coord.lastRenderedText == full {
            return
        }
        coord.lastRenderedText = full

        if textView.string != full {
            textView.string = full
            let attrs: [NSAttributedString.Key: Any] = [
                .font: Self.font,
                .foregroundColor: NSColor.labelColor,
            ]
            textView.textStorage?.setAttributes(attrs, range: NSRange(location: 0, length: (full as NSString).length))
        }

        let endIndex = (full as NSString).length
        textView.setSelectedRange(NSRange(location: endIndex, length: 0))

        if container.window?.firstResponder !== textView {
            container.window?.makeFirstResponder(textView)
        }

        // Force layout so `firstRect(forCharacterRange:)` returns the
        // post-update position synchronously.
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)

        let caretRange = NSRange(location: endIndex, length: 0)
        let rectInTextView = textView.firstRect(forCharacterRange: caretRange, actualRange: nil)
        guard let window = textView.window else { return }
        let rectInWindow = window.convertFromScreen(rectInTextView)
        let rectInContainer = container.convert(rectInWindow, from: nil)
        // Sub-pixel rounding would re-enter every tick. Only react to
        // changes the eye can see.
        let dx = abs(rectInContainer.minX - caretRect.minX)
        let dy = abs(rectInContainer.minY - caretRect.minY)
        if rectInContainer.maxY.isFinite, (dx > 0.5 || dy > 0.5) {
            // Defer so we're not mutating state during view evaluation.
            DispatchQueue.main.async {
                caretRect = rectInContainer
            }
        }
    }

    final class Container: NSView {
        let textView: NSTextView
        init(textView: NSTextView) {
            self.textView = textView
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        // Match SwiftUI's top-left origin so `convert(_, from: nil)` y
        // values feed into `.offset(y:)` correctly.
        override var isFlipped: Bool { true }
    }
}

/// `isEditable = true` so the OS draws the native caret; key events are
/// swallowed so the user can't disrupt the demo. textStorage edits still work.
private final class NoTypingTextView: NSTextView {
    override func keyDown(with event: NSEvent) {}
    override func keyUp(with event: NSEvent) {}
    override func insertText(_ string: Any, replacementRange: NSRange) {}
    override func performKeyEquivalent(with event: NSEvent) -> Bool { false }
    override var shouldDrawInsertionPoint: Bool { true }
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
            .shadow(color: Color(red: 0, green: 0.18, blue: 0.12).opacity(0.28), radius: 18, y: 8)
    }
}
