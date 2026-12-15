import AppKit
import SwiftUI

/// The real pickers, drawn inside a window instead of in their own panels. They
/// have no animations, so neither does this.
struct DemoPicker: View {
    enum Kind { case list, gifs }

    /// The insertion point, in the stage's coordinates.
    let caret: CGRect
    let kind: Kind
    @ObservedObject var list: PickerViewModel
    @ObservedObject var gifs: GifPickerViewModel

    /// Shorter than the real one, which is taller than the stage.
    private static let gifContentHeight: CGFloat = 186

    var body: some View {
        if kind == .gifs || !list.results.isEmpty {
            let frame = placement
            content
                .frame(width: frame.width, height: frame.height, alignment: .top)
                .background(PanelShadow(cornerRadius: cornerRadius))
                .offset(x: frame.minX, y: frame.minY)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .list:
            PanelGlass(cornerRadius: cornerRadius) { PickerView(viewModel: list) }
        case .gifs:
            PanelGlass(cornerRadius: cornerRadius) {
                GifPickerView(viewModel: gifs, onPick: { _ in }, onDismiss: {}, contentHeight: Self.gifContentHeight)
            }
        }
    }

    private var cornerRadius: CGFloat {
        kind == .gifs ? GifPickerLayout.cornerRadius : PickerLayout.cornerRadius
    }

    /// Where the panels would open if the stage were the screen. AppKit's
    /// origin is at the bottom.
    private var placement: CGRect {
        let stage = OnboardingStage.size
        let size = kind == .gifs
            ? CGSize(width: GifPickerLayout.width,
                     height: Self.gifContentHeight + GifPickerLayout.panelHeight - GifPickerLayout.contentHeight - 12)
            : PickerLayout.listSize(resultCount: list.results.count)
        let up = PanelPositioner.frame(
            anchor: CGRect(x: caret.minX, y: stage.height - caret.maxY, width: 0, height: caret.height),
            size: size,
            in: CGRect(origin: .zero, size: stage),
            clampMinY: true
        )
        return CGRect(x: up.minX, y: stage.height - up.maxY, width: up.width, height: up.height)
    }
}

/// The panels' own material, over whatever is behind it in this window.
private struct PanelGlass<Content: View>: NSViewRepresentable {
    let cornerRadius: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var colorScheme

    func makeCoordinator() -> NSHostingView<Content> { NSHostingView(rootView: content) }

    func makeNSView(context: Context) -> NSView {
        let hosting = context.coordinator
        // It would otherwise make room for the title bar it sits under.
        hosting.safeAreaRegions = []
        if #available(macOS 26.0, *) {
            return PopoverGlass.make(contentView: hosting, cornerRadius: cornerRadius)
        }
        let effect = NSVisualEffectView()
        effect.material = .menu
        effect.blendingMode = .withinWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = cornerRadius
        effect.layer?.masksToBounds = true
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        return effect
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.rootView = content
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView,
           let appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua) {
            PopoverGlass.match(glass, to: appearance)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

/// A panel's drop shadow, left out from under the panel because it's see-through.
private struct PanelShadow: View {
    let cornerRadius: CGFloat

    var body: some View {
        shape
            .fill(.black)
            .shadow(color: .black.opacity(0.30), radius: 14, y: 8)
            .shadow(color: .black.opacity(0.22), radius: 1)
            .mask {
                ZStack {
                    Rectangle().padding(-60)
                    shape.blendMode(.destinationOut)
                }
                .compositingGroup()
            }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }
}

/// Answers every search with the bundled GIFs, after about as long as a real
/// one takes, so the demo never touches the network.
@MainActor
final class BundledGifs: GifSearching {
    static let names = ["spongebob-woot", "spongebob-grin", "spongebob-smug",
                        "spongebob-omfg", "spongebob-band", "spongebob-crowd"]

    static func url(_ name: String) -> URL? { Bundle.main.url(forResource: name, withExtension: "gif") }

    private var pending: Task<Void, Never>?

    nonisolated init() {}

    func search(query: String, pageSize: Int, page: Int,
                completion: @escaping (Result<GifPage, GifSearchError>) -> Void) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            let assets = Self.names.compactMap { name in
                Self.url(name).map { GifAsset(id: name, thumbURL: $0, originalURL: $0, title: name) }
            }
            completion(.success(GifPage(assets: assets, hasMore: false)))
        }
    }
}
