import AppKit
import MetalKit

/// The colours of the drink, top to bottom, plus the light passing through it.
struct SodaPalette: Equatable {
    var top: SIMD3<Float>
    var middle: SIMD3<Float>
    var bottom: SIMD3<Float>
    var light: SIMD3<Float>

    static let lime = SodaPalette(
        top: [0.74, 0.95, 0.30], middle: [0.27, 0.72, 0.24],
        bottom: [0.01, 0.31, 0.24], light: [0.98, 1.00, 0.68]
    )
    static let mint = SodaPalette(
        top: [0.50, 0.92, 0.66], middle: [0.08, 0.62, 0.46],
        bottom: [0.00, 0.21, 0.24], light: [0.82, 1.00, 0.86]
    )
    static let sunlit = SodaPalette(
        top: [1.00, 0.93, 0.42], middle: [0.50, 0.82, 0.22],
        bottom: [0.02, 0.40, 0.24], light: [1.00, 0.97, 0.66]
    )

    func blended(toward other: SodaPalette, by amount: Float) -> SodaPalette {
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a + (b - a) * amount }
        return SodaPalette(top: mix(top, other.top), middle: mix(middle, other.middle),
                           bottom: mix(bottom, other.bottom), light: mix(light, other.light))
    }
}

/// Draws the drink: liquid, lime, fizz and the emoji bubbles.
@MainActor
final class SodaRenderer {
    struct Uniforms {
        var size: SIMD2<Float>
        var scale: Float
        var time: Float
        var top: SIMD4<Float>
        var middle: SIMD4<Float>
        var bottom: SIMD4<Float>
        var light: SIMD4<Float>
        var lime: SIMD4<Float>
        var bubbleCount: Int32
        var fizz: Float
        var pad: SIMD2<Float> = .zero
    }

    struct GPUBubble {
        var center: SIMD2<Float>
        var radius: Float
        var slot: Float
        var pop: Float
        var tilt: Float
        var pad: SIMD2<Float> = .zero
    }

    nonisolated static let pixelFormat: MTLPixelFormat = .bgra8Unorm
    nonisolated static let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let atlas: GlyphAtlas

    init?(device: MTLDevice, pipeline: MTLRenderPipelineState) {
        guard let queue = device.makeCommandQueue(), let atlas = GlyphAtlas(device: device) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
        self.atlas = atlas
    }

    /// Compiling takes a moment the first time, so it happens off the main thread.
    nonisolated static func makePipeline(device: MTLDevice) async throws -> MTLRenderPipelineState {
        let library = try await device.makeLibrary(source: SodaShader.source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "soda_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "soda_fragment")
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        return try await device.makeRenderPipelineState(descriptor: descriptor)
    }

    func draw(
        into pass: MTLRenderPassDescriptor,
        size: CGSize,
        scale: CGFloat,
        time: TimeInterval,
        palette: SodaPalette,
        bubbles: [SodaTank.Bubble],
        fizz: Float = 1,
        present drawable: MTLDrawable? = nil
    ) -> MTLCommandBuffer? {
        let visible = bubbles.filter(\.isVisible).prefix(SodaTank.capacity)
        var gpuBubbles = visible.map { bubble in
            GPUBubble(
                center: [Float(bubble.position.x), Float(bubble.position.y)],
                radius: Float(bubble.radius),
                slot: Float(atlas.slot(for: bubble.glyph)),
                pop: Float(bubble.pop),
                tilt: Float(bubble.tilt)
            )
        }
        // A zero-length buffer isn't allowed.
        if gpuBubbles.isEmpty {
            gpuBubbles = [GPUBubble(center: .zero, radius: 0, slot: -1, pop: 1, tilt: 0)]
        }
        // The slice hangs off the top right corner and turns very slowly.
        let lime = SIMD4<Float>(
            Float(size.width) * 0.86, 92 + sin(Float(time) * 0.35) * 5,
            182, Float(time) * 0.018 + 0.4
        )
        var uniforms = Uniforms(
            size: [Float(size.width), Float(size.height)], scale: Float(scale), time: Float(time),
            top: SIMD4(palette.top, 1), middle: SIMD4(palette.middle, 1),
            bottom: SIMD4(palette.bottom, 1), light: SIMD4(palette.light, 1),
            lime: lime, bubbleCount: Int32(visible.count), fizz: fizz
        )
        guard let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentBytes(&gpuBubbles, length: MemoryLayout<GPUBubble>.stride * gpuBubbles.count, index: 1)
        encoder.setFragmentTexture(atlas.texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        if let drawable { buffer.present(drawable) }
        buffer.commit()
        return buffer
    }
}

/// Emoji and symbols rasterised into one texture, drawn as they're first used.
@MainActor
private final class GlyphAtlas {
    private static let columns = 8
    private static let cell = 128

    let texture: MTLTexture
    private var slots: [String: Int] = [:]
    private var next = 0

    init?(device: MTLDevice) {
        let side = Self.columns * Self.cell
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: SodaRenderer.pixelFormat, width: side, height: side, mipmapped: false
        )
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        self.texture = texture
        // New textures start with undefined contents.
        let clear = [UInt8](repeating: 0, count: side * side * 4)
        texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0,
                        withBytes: clear, bytesPerRow: side * 4)
    }

    func slot(for glyph: String) -> Int {
        if let slot = slots[glyph] { return slot }
        let slot = next % (Self.columns * Self.columns)
        next += 1
        slots = slots.filter { $0.value != slot }
        slots[glyph] = slot
        draw(glyph, in: slot)
        return slot
    }

    private func draw(_ glyph: String, in slot: Int) {
        let side = Self.cell
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        bytes.withUnsafeMutableBytes { raw in
            guard let space = SodaRenderer.colorSpace, let context = CGContext(
                data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            // Symbols take the text colour; emoji bring their own.
            let text = NSAttributedString(string: glyph, attributes: [
                .font: NSFont.systemFont(ofSize: CGFloat(side) * 0.74, weight: .semibold),
                .foregroundColor: NSColor.white,
            ])
            let bounds = text.boundingRect(with: .zero, options: [.usesLineFragmentOrigin, .usesDeviceMetrics])
            text.draw(at: NSPoint(x: CGFloat(side) / 2 - bounds.midX, y: CGFloat(side) / 2 - bounds.midY))
            NSGraphicsContext.restoreGraphicsState()
        }
        texture.replace(
            region: MTLRegionMake2D((slot % Self.columns) * side, (slot / Self.columns) * side, side, side),
            mipmapLevel: 0, withBytes: bytes, bytesPerRow: side * 4
        )
    }
}
