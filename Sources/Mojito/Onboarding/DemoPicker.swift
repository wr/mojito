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

    /// The apps are drawn smaller than life, so the pickers are too.
    static let scale: CGFloat = 0.8
    /// Two rows. The real one is taller than the stage.
    private static let gifContentHeight: CGFloat = 242

    var body: some View {
        if kind == .gifs || !list.results.isEmpty {
            let frame = placement
            PanelGlass(cornerRadius: cornerRadius) {
                content
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .scaleEffect(Self.scale, anchor: .topLeading)
                    .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            }
            .background(PanelShadow(cornerRadius: cornerRadius))
            .offset(x: frame.minX, y: frame.minY)
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .list:
            PickerView(viewModel: list)
        case .gifs:
            GifPickerView(viewModel: gifs, onPick: { _ in }, onDismiss: {}, contentHeight: Self.gifContentHeight)
        }
    }

    private var cornerRadius: CGFloat {
        (kind == .gifs ? GifPickerLayout.cornerRadius : PickerLayout.cornerRadius) * Self.scale
    }

    /// Before scaling.
    private var size: CGSize {
        guard kind == .gifs else { return PickerLayout.listSize(resultCount: list.results.count) }
        return CGSize(width: GifPickerLayout.width,
                      height: Self.gifContentHeight + GifPickerLayout.panelHeight - GifPickerLayout.contentHeight - 12)
    }

    /// Where the panels would open if the stage were the screen. AppKit's
    /// origin is at the bottom.
    private var placement: CGRect {
        let stage = OnboardingStage.size
        let up = PanelPositioner.frame(
            anchor: CGRect(x: caret.minX, y: stage.height - caret.maxY, width: 0, height: caret.height),
            size: CGSize(width: size.width * Self.scale, height: size.height * Self.scale),
            in: CGRect(origin: .zero, size: stage),
            clampMinY: true
        )
        return CGRect(x: up.minX, y: stage.height - up.maxY, width: up.width, height: up.height)
    }
}

/// The panels' frosted glass, for use inside a window. Glass itself can't be
/// used here: in an active window, which the real panels never are, the style
/// they use turns clear enough to read through.
private struct PanelGlass<Content: View>: View {
    let cornerRadius: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                FrostedBackdrop()
                    .overlay(.white.opacity(veil))
                    .clipShape(shape)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(colorScheme == .dark ? 0.14 : 0.6), lineWidth: 0.5))
    }

    /// Brings the material to the panels' own brightness.
    private var veil: Double {
        guard #available(macOS 26.0, *) else { return 0 }
        return colorScheme == .dark ? 0.15 : 0.2
    }
}

private struct FrostedBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        if #available(macOS 26.0, *) { view.material = .hudWindow } else { view.material = .menu }
        view.blendingMode = .withinWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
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
