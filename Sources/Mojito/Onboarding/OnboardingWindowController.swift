import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?
    private let guide = SettingsGuide()
    private let glow = ScreenGlow()
    private var greeting: MenuBarGreeting?

    /// - Parameter menuBarIcon: the menu-bar icon's frame on screen, or nil
    ///   when it isn't on show.
    func show(permissions: PermissionsCoordinator, menuBarIcon: @escaping () -> CGRect?) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let greeting = MenuBarGreeting(icon: menuBarIcon)
        self.greeting = greeting
        let root = OnboardingRoot(
            repairing: UserDefaults.standard.bool(forKey: PrefsKey.onboardingComplete) && permissions.needsSetup,
            permissionsGranted: !permissions.needsSetup,
            guide: guide,
            greeting: greeting,
            glow: glow
        )
        .environmentObject(permissions)

        let hosting = NSHostingController(rootView: root)
        // The stage runs under the title bar.
        hosting.safeAreaRegions = []
        let window = NSWindow(contentViewController: hosting)
        window.title = "Welcome to \(AppInfo.displayName)"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        // Size THEN center — `center()` uses current size for the origin.
        window.setContentSize(OnboardingRoot.windowSize)
        window.center()
        window.delegate = OnboardingWindowDelegate.shared
        OnboardingWindowDelegate.shared.bind(controller: self)

        self.window = window
        glow.window = window
        DockIconManager.windowDidOpen()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        guide.dismiss()
        glow.dismiss()
        greeting?.dismiss()
        greeting = nil
        window?.close()
        window = nil
    }
}

@MainActor
final class OnboardingWindowDelegate: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowDelegate()
    private weak var controller: OnboardingWindowController?

    func bind(controller: OnboardingWindowController) {
        self.controller = controller
    }

    func windowWillClose(_ notification: Notification) {
        // Detach so `controller.close()` doesn't recurse into the
        // already-closing window.
        let c = controller
        controller = nil
        c?.close()
        DockIconManager.windowDidClose()
    }
}
