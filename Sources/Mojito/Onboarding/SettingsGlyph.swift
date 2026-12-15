import SwiftUI

/// Small rounded-square icons in the style of System Settings' sidebar, as
/// text runs so they can sit inline in a sentence.
enum SettingsGlyph {
    private static let side: CGFloat = 15

    /// Sized and lowered to centre on the cap height of 13 pt system text.
    static func inline(_ symbol: String, fill: NSColor, glyph: NSColor = .white) -> Text {
        Text(Image(nsImage: image(symbol, fill: fill, glyph: glyph))).baselineOffset(-3)
    }

    /// Drawn into a 3x bitmap: an image inside a line of text isn't
    /// re-rasterised for the display, so a 1x drawing comes out soft.
    private static func image(_ symbol: String, fill: NSColor, glyph: NSColor) -> NSImage {
        let scale: CGFloat = 3
        let pixels = Int(side * scale)
        let image = NSImage(size: NSSize(width: side, height: side))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return image }
        // Set before making the context so it draws in points, not pixels.
        rep.size = image.size
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return image }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            let box = NSRect(x: 0, y: 0, width: side, height: side)
            fill.setFill()
            NSBezierPath(roundedRect: box, xRadius: 3.5, yRadius: 3.5).fill()

            let config = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
                .applying(.init(paletteColors: [glyph]))
            if let mark = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                // Centre the visible glyph, not the image frame: symbol
                // images carry uneven margins around the drawing.
                let visible = mark.alignmentRect
                mark.draw(in: NSRect(
                    x: box.midX - visible.midX,
                    y: box.midY - visible.midY,
                    width: mark.size.width,
                    height: mark.size.height
                ))
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        image.addRepresentation(rep)
        return image
    }
}

/// Shown when the app was added with "Choose Apps": it looks granted to
/// macOS but can't see or type keys.
struct LimitedAccessNotice: View {
    var openSettings: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 16))
                .foregroundStyle(.orange)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(AppInfo.displayName) can't see your keyboard yet")
                    .font(.system(size: 13, weight: .medium))
                Text("It was added with Choose Apps. Remove \(AppInfo.displayName) from the list, add it again, and choose Override System Protections.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let openSettings {
                Button("Open Settings", action: openSettings)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
