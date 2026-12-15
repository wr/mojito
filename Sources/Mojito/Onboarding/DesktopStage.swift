import AppKit
import ImageIO
import SwiftUI

/// The top of the onboarding window: the user's own desktop picture, which
/// stays put while the screens change in front of it.
struct DesktopStage: View {
    static let size = CGSize(width: 600, height: 372)

    let height: CGFloat
    /// How far along onboarding is, from 0 to 1. Shifts the picture a little.
    let progress: CGFloat

    @State private var picture: CGImage?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.20, blue: 0.29), Color(red: 0.22, green: 0.48, blue: 0.40)],
                startPoint: .top, endPoint: .bottom
            )
            if let picture {
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: Self.size.width + Self.travel, height: Self.size.height)
                    .offset(x: (0.5 - progress) * Self.travel)
                    .brightness(0.045)
                    .transition(.opacity)
            }
        }
        .frame(width: Self.size.width, height: height)
        .clipped()
        .overlay { edge }
        .accessibilityHidden(true)
        .task {
            let url = NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
            let loaded = await Task.detached(priority: .userInitiated) { DesktopPicture.load(url) }.value
            withAnimation(.easeOut(duration: 0.25)) { picture = loaded }
        }
    }

    /// The same picture is behind the window, which would otherwise seem to have
    /// no top. Fades out before the corners, whose radius varies by macOS version.
    private var edge: some View {
        let light = Color.white.opacity(0.34)
        return ZStack {
            LinearGradient(stops: [.init(color: .clear, location: 0.02), .init(color: light, location: 0.12),
                                   .init(color: light, location: 0.88), .init(color: .clear, location: 0.98)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
                .frame(maxHeight: .infinity, alignment: .top)
            HStack {
                side(light)
                Spacer()
                side(light)
            }
        }
        .allowsHitTesting(false)
    }

    private func side(_ light: Color) -> some View {
        LinearGradient(colors: [.clear, light.opacity(0.6), light.opacity(0.6)], startPoint: .top, endPoint: .bottom)
            .frame(width: 1)
            .padding(.top, 14)
    }

    private static let travel: CGFloat = 60
}

enum DesktopPicture {
    private static let standard = URL(fileURLWithPath: "/System/Library/CoreServices/DefaultDesktop.heic")

    static func load(_ url: URL?) -> CGImage? {
        if let url, canRead(url, home: FileManager.default.homeDirectoryForCurrentUser), let image = thumbnail(url) {
            return image
        }
        return thumbnail(standard)
    }

    /// Reading from Documents, Downloads, photo libraries, other disks and the
    /// like makes macOS ask the user first, which a backdrop isn't worth. Only
    /// places known not to ask are used.
    static func canRead(_ url: URL, home: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().path
        guard !path.contains(".photoslibrary/") else { return false }
        return [
            "/System/Library/",
            "/Library/",
            "/Users/Shared/",
            home.path + "/Pictures/",
            home.path + "/Library/Application Support/com.apple.mobileAssetDesktop/",
        ].contains { path.hasPrefix($0) }
    }

    /// Desktop pictures run to tens of megapixels, so only a small one is decoded.
    private static func thumbnail(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800,
        ] as CFDictionary)
    }
}
