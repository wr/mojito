import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// The two things Mojito has to be allowed to do.
enum PermissionTopic: CaseIterable {
    case control
    case inputMonitoring

    var title: LocalizedStringKey {
        switch self {
        case .control:
            return ControlAccess.systemHasScopedGrants ? "System & App Protection Override" : "Accessibility"
        case .inputMonitoring:
            return "Input Monitoring"
        }
    }

    var symbol: String {
        switch self {
        case .control: return ControlAccess.systemHasScopedGrants ? "square.2.layers.3d.fill" : "accessibility"
        case .inputMonitoring: return "keyboard.fill"
        }
    }

    /// The layers symbol's drawing sits 1 pt low in its frame.
    var symbolOffset: CGFloat { symbol == "square.2.layers.3d.fill" ? -1 : 0 }

    /// The colours System Settings gives these panes.
    var tint: NSColor {
        self == .control ? .systemBlue : .systemGray
    }
}

/// Keeps a small panel of steps beside System Settings while the user is in
/// there, so they don't have to hold them in their head or switch back.
@MainActor
final class SettingsGuide: ObservableObject {
    @Published private(set) var topic: PermissionTopic?
    @Published private(set) var finished = false
    @Published fileprivate var showing: SettingsWindows.Showing = .pane

    private var panel: NSPanel?
    private var timer: Timer?
    private var lastFrame: CGRect?
    private var lastSize: CGSize?
    private var lastMoved = Date.distantPast
    private var opened = Date.distantPast
    private var arriving = false

    /// - Parameter origin: where the panel grows out of, in screen coordinates.
    func show(_ topic: PermissionTopic, from origin: CGRect?) {
        dismiss(animated: false)
        self.topic = topic
        showing = .pane
        opened = Date()
        lastFrame = nil

        let hosting = NSHostingView(rootView: SettingsGuideView(guide: self, topic: topic))
        let size = hosting.fittingSize
        let start = origin.map {
            CGRect(x: $0.midX - size.width / 2, y: $0.midY - size.height / 2, width: size.width, height: size.height)
        }
        let panel = NSPanel(
            contentRect: start ?? CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = hosting
        panel.alphaValue = 0
        self.panel = panel
        schedule(every: 0.1)
    }

    /// The permission came through: the steps give way to the way back.
    func finish(_ topic: PermissionTopic) {
        guard self.topic == topic, !finished else { return }
        guard panel?.isVisible == true else { return dismiss() }
        finished = true
    }

    func dismiss(animated: Bool = true) {
        timer?.invalidate()
        timer = nil
        topic = nil
        finished = false
        guard let panel else { return }
        self.panel = nil
        guard animated, panel.isVisible else { return panel.orderOut(nil) }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            panel.animator().alphaValue = 0
        } completionHandler: {
            panel.orderOut(nil)
        }
    }

    private func schedule(every interval: TimeInterval) {
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func follow() {
        guard let panel, !arriving else { return }
        guard SettingsWindows.isRunning else {
            // Older systems ask in a dialog first, so allow time to answer it.
            if panel.isVisible || Date().timeIntervalSince(opened) > 60 { dismiss() }
            return
        }
        guard Self.settingsIsInUse, let windows = SettingsWindows.current() else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        if windows.showing != showing { showing = windows.showing }

        let screen = NSScreen.screens.max { a, b in
            area(a.frame.intersection(windows.frame)) < area(b.frame.intersection(windows.frame))
        }
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        let target = SettingsWindows.dock(size, beside: windows.frame, in: visible)

        if panel.alphaValue == 0 {
            arrive(panel, at: target)
        } else if windows.frame != lastFrame || size != lastSize {
            // Being dragged: keep up with it, then go back to checking now and then.
            lastMoved = Date()
            panel.setFrameOrigin(target)
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
        lastFrame = windows.frame
        lastSize = size
        schedule(every: Date().timeIntervalSince(lastMoved) < 1 ? 1.0 / 60 : 0.1)
    }

    /// Out of the way once the user turns to another app. Password and Touch
    /// ID prompts come from background processes and don't count.
    private static var settingsIsInUse: Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return true }
        return front.bundleIdentifier == SettingsWindows.bundleID
            || front.processIdentifier == ProcessInfo.processInfo.processIdentifier
            || front.activationPolicy != .regular
    }

    private func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }

    private func arrive(_ panel: NSPanel, at target: CGPoint) {
        arriving = true
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if panel.frame.origin == .zero || still { panel.setFrameOrigin(target) }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = still ? 0.2 : 0.62
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
            panel.animator().setFrame(CGRect(origin: target, size: panel.frame.size), display: true)
            panel.animator().alphaValue = 1
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.arriving = false }
        }
    }
}

// MARK: - Panel

private struct SettingsGuideView: View {
    @ObservedObject var guide: SettingsGuide
    let topic: PermissionTopic

    private var name: String { AppInfo.displayName }
    private var plus: Text { SettingsGlyph.inline("plus", fill: .quaternaryLabelColor, glyph: .labelColor) }

    private struct Step {
        let title: LocalizedStringKey
        var detail: LocalizedStringKey?
        var showsApp = false
    }

    private var steps: [Step] {
        if topic == .control, ControlAccess.systemHasScopedGrants {
            return [
                Step(title: "Click \(plus) and choose \(name) under Recently Requested"),
                Step(title: "Click **Override System Protections**",
                     detail: "Don't click Choose Apps — \(name) will not work with app-level permissions."),
                Step(title: "Click all of the red OK buttons to enable the red Allow System & App Protection Override button, and click it",
                     detail: "Your Mac will ask for your password or Touch ID to confirm."),
            ]
        }
        // Asking doesn't list the app here on these systems, so it's always
        // added by hand.
        if ControlAccess.systemHasScopedGrants {
            return [
                Step(title: "Click \(plus) below the list"),
                Step(title: "Drag this into the file window:", showsApp: true),
            ]
        }
        return [
            Step(title: "Turn on \(name) in the list"),
            Step(title: "Not in the list? Click \(plus) and drag this into the file window:", showsApp: true),
        ]
    }

    private var current: Int {
        switch guide.showing {
        case .pane: return 0
        // The override's + menu belongs to its first step.
        case .adding: return steps.count == 2 ? 1 : 0
        case .choosing: return 1
        case .warnings: return steps.count - 1
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(topic.title)
                    .font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { guide.dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
            }
            .padding(.horizontal, 6)

            if guide.finished {
                wayBack
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        row(index, step)
                    }
                }
            }
        }
        .padding(10)
        .padding(.top, 2)
        .frame(width: 268)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.72))
        .background(VisualEffect(material: .popover, blending: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.10)))
        .animation(.spring(duration: 0.35, bounce: 0.15), value: current)
    }

    private var wayBack: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(.white, OnboardingStyle.green)
                .accessibilityLabel(Text("Done"))
            Spacer(minLength: 0)
            Button("Back to \(name)") {
                guide.dismiss()
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(OnboardingStyle.green)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(OnboardingStyle.greenText.opacity(0.14))
        )
    }

    private func row(_ index: Int, _ step: Step) -> some View {
        let isCurrent = index == current
        let isDone = index < current
        return HStack(alignment: .firstTextBaseline, spacing: 9) {
            // The number stays under the checkmark to hold the baseline.
            Text(verbatim: "\(index + 1)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .opacity(isDone ? 0 : 1)
                .frame(width: 20, height: 20)
                .background(Circle().fill(isCurrent || isDone ? OnboardingStyle.green : Color.primary.opacity(0.10)))
                .overlay {
                    if isDone { Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)) }
                }
                .foregroundStyle(isCurrent || isDone ? Color.white : Color.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text(step.title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(isDone ? .secondary : .primary)
                if let detail = step.detail {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                if step.showsApp { DraggableApp().padding(.top, 3) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(OnboardingStyle.greenText.opacity(isCurrent ? 0.14 : 0))
        )
    }
}

/// The app itself, for dropping into System Settings' file browser.
private struct DraggableApp: View {
    var body: some View {
        HStack(spacing: 8) {
            if let icon = AppInfo.appIcon {
                Image(nsImage: icon).resizable().frame(width: 24, height: 24)
            }
            Text(verbatim: AppInfo.displayName).font(.system(size: 12.5, weight: .medium))
            Spacer(minLength: 0)
            Image(systemName: "hand.draw").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .onDrag { NSItemProvider(contentsOf: Bundle.main.bundleURL) ?? NSItemProvider() }
    }
}
