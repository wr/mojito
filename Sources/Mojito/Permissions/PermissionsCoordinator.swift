import AppKit
import ApplicationServices
import Combine
import IOKit.hid

@MainActor
final class PermissionsCoordinator: ObservableObject {
    @Published private(set) var accessibility = false
    @Published private(set) var inputMonitoring = false
    @Published private(set) var control: ControlAccess = .none

    private let trustedAtLaunch = AXIsProcessTrusted()
    private let canPostAtLaunch = CGPreflightPostEventAccess()
    private var trustChangedSinceLaunch = false
    private var keysArriving = false

    private var timer: Timer?
    private var distributedObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?

    init() {
        refresh()
        // System posts this when an app's Accessibility status changes —
        // lets us react instantly instead of waiting for the next poll.
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.accessibility.api"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // The notification fires slightly before the AX subsystem
            // flips, so refresh now AND a moment later.
            self?.refresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.refresh() }
        }
        // Changing an Accessibility grant means switching to System Settings
        // and back. The trust state can lag a live toggle, so re-derive it
        // whenever we regain focus — by then the change has settled.
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
    }

    /// Polls on for the app's lifetime — not just until granted. Revoking
    /// Accessibility *while running* must be caught promptly: the keystroke
    /// tap teardown is driven off `accessibility` flipping false, and the
    /// distributed notification alone is private + unreliable for revocation.
    /// 2s keeps the freeze window after a revoke short without churning IPC
    /// (both checks are cheap, local).
    private static let slowPollInterval: TimeInterval = 2.0

    func startMonitoring(interval: TimeInterval = slowPollInterval) {
        refresh()
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        // Let the OS coalesce these wakeups — detection latency isn't tight.
        t.tolerance = interval / 4
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        let ax = AXIsProcessTrusted()
        let im = checkInputMonitoring()
        if ax != trustedAtLaunch { trustChangedSinceLaunch = true }
        if !ax { keysArriving = false }
        let resolved = ControlAccess.resolve(
            trusted: ax,
            scopedGrants: ControlAccess.systemHasScopedGrants,
            launchReadingValid: trustedAtLaunch && !trustChangedSinceLaunch,
            canPostAtLaunch: canPostAtLaunch,
            keysArriving: keysArriving
        )
        if resolved != control {
            control = resolved
            DebugRecorder.record(.permissions, "control", ["state": "\(resolved)"])
        }
        if ax != accessibility {
            accessibility = ax
            DebugRecorder.record(.permissions, ax ? "axGranted" : "axRevoked")
        }
        if im != inputMonitoring {
            inputMonitoring = im
            DebugRecorder.record(.permissions, im ? "inputGranted" : "inputRevoked")
        }
    }

    /// `IOHIDCheckAccess` is cheap and idempotent. `CGEvent.tapCreate` as
    /// a probe would fire the system Input Monitoring alert before our
    /// onboarding can introduce it — `promptInputMonitoring()` is the
    /// only sanctioned entry point.
    private func checkInputMonitoring() -> Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// Called when the KeyMonitor tap dies (user revoked Input Monitoring).
    func handleInputMonitoringLost() {
        inputMonitoring = false
        startMonitoring()
    }

    var allGranted: Bool { accessibility && inputMonitoring }

    /// True when setup has something to fix. A limited grant still counts as
    /// `allGranted` so the key tap runs and can prove the reading wrong.
    var needsSetup: Bool { !allGranted || control == .limited }

    /// A real key came through the event tap, which only happens with full
    /// access.
    func confirmKeysArriving() {
        guard !keysArriving else { return }
        keysArriving = true
        refresh()
    }

    /// Fires the system prompt the first time. Returns true if already
    /// trusted, false otherwise.
    @discardableResult
    func promptAccessibility() -> Bool {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: kCFBooleanTrue!] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    func promptInputMonitoring() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// For systems with scoped grants. The request shows no dialog there, but
    /// it lists the app under Recently Requested in the + menu of the
    /// override pane, so the user can pick it without the file browser.
    func openControlSettings() {
        promptAccessibility()
        openAccessibilitySettings()
    }

    func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }
}
