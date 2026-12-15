import SwiftUI

/// Turn emoji, symbols and GIFs on or off and pick what each one is typed
/// with. Edits persist immediately.
struct FeaturesStep: View {
    let scene: SodaScene

    @State private var triggers: TriggerConfig = TriggerConfigStore.load()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                bubble("😀", on: triggers.emoji.enabled)
                bubble("★", on: triggers.symbols.enabled)
                bubble("GIF", on: triggers.gif.enabled)
            }
            .frame(height: OnboardingStep.features.stageHeight)
            .entrance(0)

            OnboardingCopy(
                title: Text("What should \(AppInfo.displayName) autofill?"),
                subtitle: Text("You can also configure the trigger key if you'd like.")
            )
            .padding(.top, 24)

            OnboardingGroup {
                row(.emoji, icon: "face.smiling.fill", tint: .orange, title: "Emoji",
                    subtitle: "Type a shortcut to insert any emoji.", setting: $triggers.emoji)
                row(.symbols, icon: "command", tint: .indigo, title: "Symbols",
                    subtitle: "Symbols like ★ ✓ ÷ ©.", setting: $triggers.symbols,
                    follows: $triggers.symbolsFollowEmoji)
                row(.gif, icon: "photo.fill", tint: .pink, title: "GIF search",
                    subtitle: "GIFs from KLIPY.", setting: $triggers.gif, isLast: true)
            }
            .frame(width: 500)
            .padding(.top, 24)
            .entrance(2)
        }
        .onChange(of: triggers) { old, new in
            TriggerConfigStore.save(new)
            if new.emoji.enabled, !old.emoji.enabled { scene.celebrate("😀", count: 5) }
            if new.symbols.enabled, !old.symbols.enabled { scene.celebrate("★", count: 5) }
            if new.gif.enabled, !old.gif.enabled { scene.celebrate("🎬", count: 5) }
        }
    }

    private func bubble(_ label: String, on: Bool) -> some View {
        GlassBubble(diameter: 72) {
            Text(verbatim: label)
                .font(.system(size: label.count > 1 ? 19 : 32, weight: .heavy, design: .rounded))
                .onGlass()
        }
        .scaleEffect(on ? 1 : 0.78)
        .opacity(on ? 1 : 0.45)
        .animation(.spring(duration: 0.45, bounce: 0.4), value: on)
        .accessibilityHidden(true)
    }

    private func row(
        _ mode: TriggerMode, icon: String, tint: Color, title: LocalizedStringKey, subtitle: LocalizedStringKey,
        setting: Binding<Trigger>, follows: Binding<Bool>? = nil, isLast: Bool = false
    ) -> some View {
        OnboardingRow(isLast: isLast) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.gradient)
                    .frame(width: 32, height: 32)
                    .overlay {
                        Image(systemName: icon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 14, weight: .medium))
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if setting.wrappedValue.enabled {
                    TriggerPicker(
                        mode: mode,
                        open: setting.open,
                        takenOpens: takenOpens(excluding: mode),
                        defaultOpen: defaultOpen(mode),
                        sameAsEmoji: follows,
                        defaultFollowsEmoji: follows != nil && TriggerConfig.default.symbolsFollowEmoji,
                        showsLabel: false
                    )
                    .transition(.opacity)
                }
                Toggle(title, isOn: setting.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OnboardingStyle.green)
            }
            .frame(minHeight: 40)
            .animation(.easeOut(duration: 0.18), value: setting.wrappedValue.enabled)
        }
    }

    private func defaultOpen(_ mode: TriggerMode) -> String {
        switch mode {
        case .symbols: return TriggerConfig.default.symbols.open
        case .gif:     return TriggerConfig.default.gif.open
        default:       return TriggerConfig.default.emoji.open
        }
    }

    /// Opens claimed by the other active triggers, so each menu grays collisions.
    private func takenOpens(excluding mode: TriggerMode) -> Set<String> {
        var normalized = triggers
        normalized.normalize()
        return Set(normalized.active.filter { $0.mode != mode }.map(\.open))
    }
}
