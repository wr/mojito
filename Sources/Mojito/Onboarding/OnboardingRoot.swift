import SwiftUI

struct OnboardingRoot: View {
    static let windowSize = NSSize(width: 600, height: 620)

    /// Only the permissions need fixing; the rest was done before.
    let repairing: Bool
    let guide: SettingsGuide
    let greeting: MenuBarGreeting
    let glow: ScreenGlow

    @EnvironmentObject private var permissions: PermissionsCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: OnboardingStep
    /// The practice screens that have been done.
    @State private var practiced: Set<OnboardingStep> = []
    @State private var steps: [OnboardingStep]

    init(repairing: Bool, permissionsGranted: Bool, guide: SettingsGuide, greeting: MenuBarGreeting, glow: ScreenGlow) {
        self.repairing = repairing
        self.guide = guide
        self.greeting = greeting
        self.glow = glow
        // Not `object(forKey:) as? Int`: a launch argument arrives as a string.
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: PrefsKey.onboardingStep) == nil
            ? nil : defaults.integer(forKey: PrefsKey.onboardingStep)
        let steps = OnboardingStep.all(for: TriggerConfigStore.load())
        let resumed = OnboardingStep.resume(saved: saved, permissionsGranted: permissionsGranted)
        _steps = State(initialValue: steps)
        _step = State(initialValue: repairing
            ? .permissions : steps.first { $0.rawValue >= resumed.rawValue } ?? .welcome)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(nsColor: .windowBackgroundColor)

            OnboardingStage(height: step.stageHeight)

            // `.id(step)` makes each step a distinct view for the transition.
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.bottom, Self.footerHeight)
                .id(step)
                .transition(.focus(reduceMotion: reduceMotion))

            footer
                .frame(height: Self.footerHeight)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: Self.windowSize.width, height: Self.windowSize.height)
        .onAppear {
            permissions.startMonitoring(interval: 0.5)
            clearFocus()
        }
        .onChange(of: step) { _, new in
            clearFocus()
            if !repairing { UserDefaults.standard.set(new.rawValue, forKey: PrefsKey.onboardingStep) }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            WelcomeStep()
        case .permissions:
            PermissionsStep(
                control: access.control,
                inputMonitoringGranted: access.inputMonitoring,
                guide: guide,
                open: openSettings
            )
        case .practiceEmoji, .practiceSymbols:
            PracticeStep(
                shortcode: step.shortcode(TriggerConfigStore.load()) ?? "",
                forSymbols: step == .practiceSymbols,
                isFirst: step == steps.first(where: \.isPractice),
                isLast: step == steps.last(where: \.isPractice),
                landed: { [step] in finishPractice(step) }
            )
        case .features:
            FeaturesStep()
        case .preferences:
            PreferencesStep()
        case .ready:
            ReadyStep(greet: greeting.play, glow: glow.pulse)
        }
    }

    // MARK: - Footer

    private static let footerHeight: CGFloat = 76

    private var footer: some View {
        ZStack {
            // Nothing left to count on the last screen, and its buttons can be wide.
            if !repairing, step != .ready { dots.transition(.opacity) }
            HStack(spacing: 10) {
                if !repairing, step != .welcome, step != .ready {
                    Button { go(-1) } label: {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.primary.opacity(0.07)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Back"))
                    .transition(.opacity)
                }
                Spacer()
                // Saves a trip to the menu bar for people who want to tweak
                // things right after setup.
                if step == .ready {
                    Button("Open settings") { finish(openingSettings: true) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.extraLarge)
                }
                primary
            }
            .padding(.horizontal, 24)
        }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(steps, id: \.self) { item in
                Capsule()
                    .fill(item == step ? OnboardingStyle.greenText : Color.primary.opacity(0.16))
                    .frame(width: item == step ? 18 : 6, height: 6)
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: step)
        .accessibilityElement()
        .accessibilityLabel(Text("Step \((steps.firstIndex(of: step) ?? 0) + 1) of \(steps.count)"))
    }

    @ViewBuilder
    private var primary: some View {
        if step.isPractice, !practiced.contains(step) {
            // Not the default button: Return belongs to the picker here.
            Button("Skip") { advance() }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
        } else {
            Button { advance() } label: {
                // The button resizes; its old and new words shouldn't overlap.
                Text(primaryLabel).contentTransition(.identity)
            }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.extraLarge)
                .tint(OnboardingStyle.green)
                .keyboardShortcut(.defaultAction)
                .disabled(step == .permissions && !(access.control == .full && access.inputMonitoring))
        }
    }

    private var primaryLabel: LocalizedStringKey {
        if repairing || step == .ready { return "Done" }
        return step == .welcome ? "Get started" : "Continue"
    }

    // MARK: - Moving between steps

    private func advance() {
        if repairing || step == .ready { finish() } else { go(1) }
    }

    private func go(_ offset: Int) {
        // Turning a kind of shortcut on or off adds or removes its practice.
        steps = OnboardingStep.all(for: TriggerConfigStore.load())
        guard let next = offset > 0 ? steps.first(where: { $0.rawValue > step.rawValue })
                                    : steps.last(where: { $0.rawValue < step.rawValue }) else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.55, bounce: 0.12)) {
            step = next
        }
    }

    /// The last one waits for Continue; the others move on once it has sunk in.
    private func finishPractice(_ done: OnboardingStep) {
        practiced.insert(done)
        guard done != steps.last(where: \.isPractice) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            if step == done { go(1) }
        }
    }

    /// With keyboard navigation on, a new screen otherwise opens with a focus
    /// ring on its first control, which reads as a suggestion to press it. Tab
    /// still reaches every control.
    private func clearFocus() {
        DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
    }

    private func finish(openingSettings: Bool = false) {
        UserDefaults.standard.set(true, forKey: PrefsKey.onboardingComplete)
        UserDefaults.standard.removeObject(forKey: PrefsKey.onboardingStep)
        NotificationCenter.default.post(name: .mojitoOnboardingFinished, object: nil)
        if openingSettings { NotificationCenter.default.post(name: .mojitoShouldOpenSettings, object: nil) }
    }

    // MARK: - Permissions

    private var access: (control: ControlAccess, inputMonitoring: Bool) {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["MOJITO_ONBOARDING_ACCESS"] {
        case "none": return (.none, false)
        case "limited": return (.limited, false)
        case "control": return (.full, false)
        case "full": return (.full, true)
        default: break
        }
        #endif
        return (permissions.control, permissions.inputMonitoring)
    }

    /// Asking first gets the app listed in System Settings where it can be.
    /// Before scoped grants it also brings up a dialog that leads there, but
    /// only the first time, so after that the pane is opened directly.
    @State private var asked: Set<PermissionTopic> = []

    private func openSettings(_ topic: PermissionTopic) {
        let asksInDialog = !ControlAccess.systemHasScopedGrants && asked.insert(topic).inserted
        switch topic {
        case .control:
            if asksInDialog { permissions.promptAccessibility() } else { permissions.openControlSettings() }
        case .inputMonitoring:
            permissions.promptInputMonitoring()
            if !asksInDialog { permissions.openInputMonitoringSettings() }
        }
    }
}

extension Notification.Name {
    static let mojitoOnboardingFinished = Notification.Name("mojitoOnboardingFinished")
    static let mojitoShouldOpenSettings = Notification.Name("mojitoShouldOpenSettings")
    /// Re-runs guided setup without resetting onboarding state.
    static let mojitoShouldShowOnboarding = Notification.Name("mojitoShouldShowOnboarding")
    /// Opens the full-library emoji browser window.
    static let mojitoShouldOpenBrowser = Notification.Name("mojitoShouldOpenBrowser")
    /// Starts the engine early (onboarding's practice field).
    static let mojitoShouldStartEngine = Notification.Name("mojitoShouldStartEngine")
}
