import CoreGraphics

/// The screens of onboarding, in order.
enum OnboardingStep: Int, CaseIterable {
    case welcome
    case permissions
    case practice
    case features
    case preferences
    case ready

    /// How much of the drink shows above the screen's text.
    var stageHeight: CGFloat {
        switch self {
        case .welcome, .practice: return SodaScene.size.height
        case .permissions, .features, .preferences: return 180
        case .ready: return 318
        }
    }

    var palette: SodaPalette {
        switch self {
        case .welcome, .features: return .lime
        case .permissions, .preferences, .practice: return .mint
        case .ready: return .sunlit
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
