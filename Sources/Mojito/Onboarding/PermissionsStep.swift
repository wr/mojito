import SwiftUI

struct PermissionsStep: View {
    let control: ControlAccess
    let inputMonitoringGranted: Bool
    @ObservedObject var guide: SettingsGuide
    /// Asks macOS for the permission and opens its pane in System Settings.
    let open: (PermissionTopic) -> Void

    @State private var showPrivacyDetails = false
    @State private var relaunching = false
    @State private var cards: [PermissionTopic: CGRect] = [:]

    private var name: String { AppInfo.displayName }
    private var allGranted: Bool { granted(.control) && granted(.inputMonitoring) }

    private func granted(_ topic: PermissionTopic) -> Bool {
        topic == .control ? control == .full : inputMonitoringGranted
    }

    /// The one to do next gets the prominent button.
    private var next: PermissionTopic? { PermissionTopic.allCases.first { !granted($0) } }

    var body: some View {
        VStack(spacing: 0) {
            // Until Mojito is allowed to, the shortcode just sits there.
            AppWindow(title: "Maya") {
                ChatThread(messages: [.theirs(0, "how far away are you?")]) {
                    TypedLine(content: .init(
                        before: "two minutes ",
                        shortcode: allGranted ? "" : ":taxi",
                        glyph: allGranted ? "🚕" : ""
                    ))
                }
            }
            .onStage(.permissions)
            .accessibilityHidden(true)
            .entrance(0)

            OnboardingCopy(
                title: Text("\(name) needs your permission"),
                subtitle: Text("\(name) types in your other apps, so macOS asks you first.")
            )
            .padding(.top, 24)

            VStack(spacing: 10) {
                card(.control)
                card(.inputMonitoring)
            }
            .frame(width: 480)
            .padding(.top, 24)
            .entrance(2)

            footnote
                .font(.system(size: 13))
                .padding(.top, 16)
                .entrance(3)
        }
        .sheet(isPresented: $showPrivacyDetails) { PrivacyDetailsSheet() }
        .onAppear { relaunchIfUnverified() }
        .onDisappear { guide.dismiss() }
        .onChange(of: control) { _, new in
            if new.isUsable { guide.finish(.control) }
            relaunchIfUnverified()
        }
        .onChange(of: inputMonitoringGranted) { _, granted in
            if granted { guide.finish(.inputMonitoring) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if guide.finished { guide.dismiss() }
            relaunchIfUnverified()
        }
    }

    @ViewBuilder
    private var footnote: some View {
        if relaunching {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Reopening \(name) to finish…").foregroundStyle(.secondary)
            }
        } else {
            VStack(spacing: 8) {
                Button("What about my privacy?") { showPrivacyDetails = true }
                    .buttonStyle(.plain)
                    .foregroundStyle(OnboardingStyle.greenText)
                // Before scoped grants, a fresh grant sometimes only registers
                // on a clean launch.
                if !ControlAccess.systemHasScopedGrants, !allGranted {
                    HStack(spacing: 4) {
                        Text("Already allowed but still not detected?").foregroundStyle(.secondary)
                        Button("Quit & Reopen") { AppRelauncher.relaunch() }
                            .buttonStyle(.plain)
                            .foregroundStyle(OnboardingStyle.greenText)
                    }
                }
            }
        }
    }

    // MARK: - Cards

    private func card(_ topic: PermissionTopic) -> some View {
        let done = granted(topic)
        let guiding = guide.topic == topic && !done
        let limited = topic == .control && control == .limited
        return HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(nsColor: topic.tint).gradient)
                .frame(width: 38, height: 38)
                .overlay {
                    Image(systemName: topic.symbol)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white)
                        .offset(y: topic.symbolOffset)
                }

            VStack(alignment: .leading, spacing: 2) {
                title(topic, warns: limited && !guiding)
                    .font(.system(size: 14, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                detail(topic, guiding: guiding, limited: limited)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory(topic, done: done, guiding: guiding, limited: limited)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background {
            ZStack {
                shape.fill(Color(nsColor: .controlBackgroundColor)).opacity(guiding ? 0 : 1)
                shape.fill(OnboardingStyle.greenText.opacity(done ? 0.10 : 0))
            }
        }
        .overlay {
            if guiding {
                shape.strokeBorder(OnboardingStyle.greenText.opacity(0.55),
                                   style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            } else {
                shape.strokeBorder(limited ? Color.orange.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
        .background(ScreenFrameReader { cards[topic] = $0 })
        .animation(.spring(duration: 0.4, bounce: 0.15), value: guiding)
        .animation(.spring(duration: 0.4, bounce: 0.15), value: done)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    private func title(_ topic: PermissionTopic, warns: Bool) -> Text {
        guard warns else { return Text(topic.title) }
        let sign = Text(Image(systemName: "exclamationmark.triangle.fill")).foregroundStyle(.orange)
        return Text(topic.title) + Text(verbatim: " ") + sign
    }

    private func detail(_ topic: PermissionTopic, guiding: Bool, limited: Bool) -> Text {
        if guiding { return Text("Follow the steps beside System Settings.") }
        switch topic {
        case .control where limited:
            return Text("It was added with Choose Apps. Remove \(name) from the list, add it again, and choose Override System Protections.")
        case .control:
            return Text("To find your cursor and type the emoji there.")
        case .inputMonitoring:
            return Text("To know when you type `:`. Keystrokes aren't saved.")
        }
    }

    @ViewBuilder
    private func accessory(_ topic: PermissionTopic, done: Bool, guiding: Bool, limited: Bool) -> some View {
        if done {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(.white, OnboardingStyle.green)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .accessibilityLabel(Text("Done"))
        } else if topic == next {
            Button(guiding || limited ? "Open Settings" : "Allow") { start(topic) }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(OnboardingStyle.green)
        } else {
            Button("Allow") { start(topic) }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
    }

    private func start(_ topic: PermissionTopic) {
        open(topic)
        guide.show(topic, from: cards[topic])
    }

    /// A grant made while running can't be read back until the next launch.
    /// Wait until the user is back in this window so the relaunch doesn't
    /// pull them out of System Settings mid-step.
    private func relaunchIfUnverified() {
        guard control == .unverified, !relaunching, NSApp.isActive else { return }
        relaunching = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { AppRelauncher.relaunch() }
    }
}
