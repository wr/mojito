import AppKit
import Combine
import MetalKit
import SwiftUI

/// The drink, shared by every onboarding screen so it carries on uninterrupted
/// while the screens in front of it change.
@MainActor
final class SodaScene: ObservableObject {
    /// The drawing is always this tall; shorter stages show the top of it.
    nonisolated static let size = CGSize(width: 600, height: 372)

    fileprivate(set) var tank = SodaTank(size: SodaScene.size)
    fileprivate(set) var palette: SodaPalette = .lime
    fileprivate var targetPalette: SodaPalette = .lime
    fileprivate var pointer: CGPoint?
    /// The lowest part of the drink on show, where new bubbles come from.
    fileprivate var floor = SodaScene.size.height

    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    func pour(_ palette: SodaPalette) {
        targetPalette = palette
        if reduceMotion { self.palette = palette }
    }

    /// Marks an insertion: one bubble leaves the caret and more follow from
    /// the bottom of the glass.
    func celebrate(_ glyph: String, from origin: CGPoint? = nil, count: Int = 7) {
        guard !reduceMotion else { return }
        if let origin { tank.release(glyph, at: origin) }
        tank.release(glyph, count: count, from: floor)
    }

    fileprivate func advance(by elapsed: TimeInterval) {
        tank.step(elapsed, pointer: pointer)
        palette = palette.blended(toward: targetPalette, by: Float(1 - exp(-elapsed * 2.6)))
    }
}

struct SodaStage: View {
    let scene: SodaScene
    let palette: SodaPalette
    /// How much of the drink to show.
    let height: CGFloat

    var body: some View {
        ZStack {
            // Shows for the moment the shader takes to compile, and stands in
            // for it on a Mac without Metal.
            LinearGradient(
                colors: [palette.top, palette.middle, palette.bottom].map(Self.color),
                startPoint: .top, endPoint: .bottom
            )
            SodaMetalView(scene: scene)
        }
        .frame(width: SodaScene.size.width, height: SodaScene.size.height)
        .frame(height: height, alignment: .top)
        .clipped()
        .contentShape(Rectangle())
        .accessibilityHidden(true)
        .onAppear {
            scene.pour(palette)
            scene.floor = height
        }
        .onChange(of: height) { _, new in scene.floor = new }
        .onChange(of: palette) { _, new in scene.pour(new) }
    }

    private static func color(_ rgb: SIMD3<Float>) -> Color {
        Color(.displayP3, red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z))
    }
}

private struct SodaMetalView: NSViewRepresentable {
    let scene: SodaScene

    func makeNSView(context: Context) -> SodaView { SodaView(scene: scene) }
    func updateNSView(_ view: SodaView, context: Context) {}
}

@MainActor
private final class SodaView: MTKView, MTKViewDelegate {
    /// Kept for the life of the app so reopening onboarding starts at once.
    private static var pipeline: MTLRenderPipelineState?

    private let scene: SodaScene
    private var renderer: SodaRenderer?
    private var lastFrame: CFTimeInterval?
    /// Starts part-way in: at zero every column of fizz is lined up.
    private var time: TimeInterval = 40
    private var occlusion: AnyCancellable?

    init(scene: SodaScene) {
        self.scene = scene
        super.init(frame: CGRect(origin: .zero, size: SodaScene.size), device: MTLCreateSystemDefaultDevice())
        colorPixelFormat = SodaRenderer.pixelFormat
        colorspace = SodaRenderer.colorSpace
        preferredFramesPerSecond = 60
        isPaused = true
        enableSetNeedsDisplay = scene.reduceMotion
        alphaValue = 0
        delegate = self
        Task { await prepare() }
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func prepare() async {
        guard let device else { return }
        if Self.pipeline == nil { Self.pipeline = try? await SodaRenderer.makePipeline(device: device) }
        guard let pipeline = Self.pipeline else { return }
        renderer = SodaRenderer(device: device, pipeline: pipeline)
        updatePaused()
        if scene.reduceMotion { needsDisplay = true }
        fadeIn()
    }

    private func fadeIn() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            animator().alphaValue = 1
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        occlusion = window.map { window in
            NotificationCenter.default
                .publisher(for: NSWindow.didChangeOcclusionStateNotification, object: window)
                .sink { [weak self] _ in self?.updatePaused() }
        }
        updatePaused()
    }

    /// No frames while nobody can see them.
    private func updatePaused() {
        let visible = window?.occlusionState.contains(.visible) ?? false
        isPaused = renderer == nil || scene.reduceMotion || !visible
        if isPaused { lastFrame = nil }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let elapsed = lastFrame.map { now - $0 } ?? 0
        lastFrame = now
        time += min(elapsed, 0.1)
        scene.advance(by: elapsed)
        guard let renderer, let pass = currentRenderPassDescriptor, let drawable = currentDrawable else { return }
        _ = renderer.draw(
            into: pass, size: bounds.size, scale: drawableSize.width / max(bounds.width, 1),
            time: time, palette: scene.palette, bubbles: scene.tank.bubbles, present: drawable
        )
    }

    // MARK: - Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self
        ))
    }

    private func stagePoint(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: point.x, y: isFlipped ? point.y : bounds.height - point.y)
    }

    override func mouseMoved(with event: NSEvent) { scene.pointer = stagePoint(event) }
    override func mouseExited(with event: NSEvent) { scene.pointer = nil }

    /// Bubbles burst when clicked; anywhere else drags the window.
    override func mouseDown(with event: NSEvent) {
        if !scene.tank.pop(at: stagePoint(event)) { window?.performDrag(with: event) }
    }
}
