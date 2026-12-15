import AppKit

/// Where System Settings is on screen and what it's showing, read from the
/// window list. Positions and sizes there need no permission, which matters
/// because this runs before the user has granted any.
struct SettingsWindows: Equatable {
    enum Showing: Equatable {
        /// The pane itself, with nothing in front of it.
        case pane
        /// The + menu or the file browser, where an app is picked.
        case adding
        /// The question between single apps and everything.
        case choosing
        /// The tall list of warnings that each need an OK.
        case warnings
    }

    /// The main window, in AppKit screen coordinates.
    var frame: CGRect
    var showing: Showing

    static let bundleID = "com.apple.systempreferences"

    private static var app: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }

    /// System Settings quits when its window closes.
    static var isRunning: Bool { app != nil }

    static func current() -> SettingsWindows? {
        guard let app,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]],
              let primary = NSScreen.screens.first
        else { return nil }
        let windows = list.compactMap { info -> Window? in
            guard (info[kCGWindowOwnerPID] as? pid_t) == app.processIdentifier,
                  let layer = info[kCGWindowLayer] as? Int,
                  let bounds = info[kCGWindowBounds] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return Window(layer: layer, frame: rect)
        }
        return resolve(windows, primaryHeight: primary.frame.height)
    }

    struct Window: Equatable {
        let layer: Int
        /// Origin at the top left of the primary display.
        let frame: CGRect
    }

    /// - Parameter windows: System Settings' windows, front to back.
    static func resolve(_ windows: [Window], primaryHeight: CGFloat) -> SettingsWindows? {
        // Sheets and panels sit in front of the window they belong to.
        guard let mainIndex = windows.lastIndex(where: { $0.layer == 0 && $0.frame.height > 200 }) else { return nil }
        let main = windows[mainIndex].frame
        let front = windows[..<mainIndex].filter { $0.frame.width > 80 && $0.frame.height > 40 }

        let showing: Showing
        if front.contains(where: { $0.layer >= Int(CGWindowLevelForKey(.popUpMenuWindow)) || $0.frame.width > 600 }) {
            showing = .adding
        } else if front.contains(where: { $0.frame.height > 480 }) {
            showing = .warnings
        } else if front.contains(where: { $0.frame.height > 160 }) {
            showing = .choosing
        } else {
            showing = .pane
        }
        let flipped = CGRect(x: main.minX, y: primaryHeight - main.maxY, width: main.width, height: main.height)
        return SettingsWindows(frame: flipped, showing: showing)
    }

    /// Puts a panel of `size` beside the window: on the right if there's room,
    /// otherwise the left, otherwise over the right edge of the screen.
    static func dock(_ size: CGSize, beside window: CGRect, in visible: CGRect) -> CGPoint {
        let gap: CGFloat = 12
        let x: CGFloat
        if window.maxX + gap + size.width <= visible.maxX {
            x = window.maxX + gap
        } else if window.minX - gap - size.width >= visible.minX {
            x = window.minX - gap - size.width
        } else {
            x = visible.maxX - gap - size.width
        }
        // Level with the top of the pane's content, clear of the toolbar.
        let y = window.maxY - 52 - size.height
        return CGPoint(x: x, y: min(max(y, visible.minY + gap), visible.maxY - gap - size.height))
    }
}
