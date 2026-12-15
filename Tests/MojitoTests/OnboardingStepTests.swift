import Testing
@testable import Mojito

struct OnboardingStepTests {

    @Test func startsAtTheBeginning() {
        #expect(OnboardingStep.resume(saved: nil, permissionsGranted: true) == .welcome)
        #expect(OnboardingStep.resume(saved: 99, permissionsGranted: true) == .welcome)
    }

    @Test func resumesWhereItLeftOff() {
        for step in OnboardingStep.allCases where step != .ready {
            #expect(OnboardingStep.resume(saved: step.rawValue, permissionsGranted: true) == step)
        }
    }

    @Test func neverResumesIntoTheFinish() {
        #expect(OnboardingStep.resume(saved: OnboardingStep.ready.rawValue, permissionsGranted: true) == .welcome)
    }

    @Test func practicesEachKindOfShortcutOnItsOwnScreen() {
        let steps = OnboardingStep.all(for: .default)
        #expect(steps == OnboardingStep.allCases)
        #expect(steps.compactMap { $0.shortcode(.default) } == [":tada", "::star"])
    }

    @Test func practiceFollowsTheTriggersTheUserHas() {
        var triggers = TriggerConfig.default
        triggers.emoji.open = ";"
        triggers.symbols.enabled = false
        #expect(OnboardingStep.all(for: triggers).compactMap { $0.shortcode(triggers) } == [";tada"])

        triggers.symbols.enabled = true
        triggers.symbolsFollowEmoji = true
        #expect(!OnboardingStep.all(for: triggers).contains(.practiceSymbols))
    }

    @Test func laterScreensWaitForThePermissions() {
        for step in [OnboardingStep.practiceEmoji, .practiceSymbols, .features, .preferences] {
            #expect(OnboardingStep.resume(saved: step.rawValue, permissionsGranted: false) == .permissions)
        }
        #expect(OnboardingStep.resume(saved: OnboardingStep.permissions.rawValue, permissionsGranted: false) == .permissions)
    }
}

@MainActor
struct PracticeStepTests {

    @Test func noticesWhatWasInsertedButNotWhatWasTyped() {
        #expect(PracticeStep.insertedGlyphs(in: ":tada").isEmpty)
        #expect(PracticeStep.insertedGlyphs(in: "naïve — “déjà vu” 日本語…").isEmpty)
        #expect(PracticeStep.insertedGlyphs(in: "a 🎉 b 👋🏽 ★ ÷ 1️⃣") == ["🎉", "👋🏽", "★", "÷", "1️⃣"])
    }

    /// The prompts promise these, so they have to be what comes up.
    @Test func thePromptedShortcodesFindTheirGlyphs() {
        func top(_ query: String, _ corpus: SearchCorpus) -> String? {
            FuzzyMatcher.search(query: query, in: EmojiDatabase.shared, usage: [:], corpus: corpus,
                                useFrequencyBoost: false, limit: 5).first?.emoji.character
        }
        #expect(top("tada", .emojiOnly) == "🎉")
        #expect(top("star", .symbolsOnly).map { !PracticeStep.insertedGlyphs(in: $0).isEmpty } == true)
    }
}
