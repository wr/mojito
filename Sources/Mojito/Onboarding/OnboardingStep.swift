import CoreGraphics

/// The screens of onboarding, in order.
enum OnboardingStep: Int, CaseIterable {
    case welcome
    case permissions
    case practiceEmoji
    case practiceSymbols
    case features
    case preferences
    case ready

    /// How much of the backdrop shows above the screen's text.
    var stageHeight: CGFloat {
        switch self {
        case .welcome: return OnboardingStage.size.height
        case .practiceEmoji, .practiceSymbols: return 372
        case .permissions, .features, .preferences: return 180
        case .ready: return OnboardingRoot.windowSize.height
        }
    }

    /// The screens to go through. There's nothing to practice for a kind of
    /// shortcut that's turned off.
    static func all(for triggers: TriggerConfig) -> [OnboardingStep] {
        allCases.filter { !$0.isPractice || $0.shortcode(triggers) != nil }
    }

    var isPractice: Bool { self == .practiceEmoji || self == .practiceSymbols }

    /// What to type on a practice screen, using the triggers the user has now.
    func shortcode(_ triggers: TriggerConfig) -> String? {
        switch self {
        case .practiceEmoji where triggers.emoji.enabled:
            return triggers.emoji.open + "tada"
        case .practiceSymbols where triggers.symbols.enabled && !triggers.symbolsFollowEmoji:
            return triggers.symbols.open + "star"
        default:
            return nil
        }
    }

    /// Where to open onboarding. A fresh grant sometimes only registers after
    /// a quit and reopen, so the last screen is remembered. Screens past the
    /// permissions need them, and the finish is never resumed into.
    static func resume(saved: Int?, permissionsGranted: Bool) -> OnboardingStep {
        guard let saved, let step = OnboardingStep(rawValue: saved), step != .ready else { return .welcome }
        guard step.rawValue > permissions.rawValue, !permissionsGranted else { return step }
        return .permissions
    }
}
