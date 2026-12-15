import SwiftUI

struct PreferencesStep: View {
    @AppStorage(PrefsKey.skinTone) private var skinToneRaw: String = SkinTone.default.rawValue
    @AppStorage(PrefsKey.replaceSystemEmojiPickerEnabled) private var replacePicker: Bool = false
    @AppStorage(PrefsKey.launchAtLogin) private var launchAtLogin: Bool = false
    @State private var autoUpdates: Bool = UpdaterCoordinator.shared.automaticUpdates
    @State private var replaceNeedsLogout = false

    private var tone: SkinTone { SkinTone(rawValue: skinToneRaw) ?? .default }

    var body: some View {
        VStack(spacing: 0) {
            AppWindow(title: "Maya") {
                HStack(alignment: .top) {
                    ChatBubble(message: .theirs(0, "live long and prosper"))
                    Spacer()
                    Text(tone.swatchEmoji)
                        .font(.system(size: 58))
                        .id(tone)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
            }
            .animation(.spring(duration: 0.4, bounce: 0.45), value: tone)
            .onStage(.preferences)
            .accessibilityHidden(true)
            .entrance(0)

            OnboardingCopy(
                title: Text("Make it yours"),
                subtitle: Text("You can change all of this later in Settings.")
            )
            .padding(.top, 24)

            OnboardingGroup {
                OnboardingRow {
                    HStack {
                        Text("Skin tone")
                        Spacer(minLength: 12)
                        swatches
                    }
                }
                OnboardingRow {
                    toggle(isOn: $replacePicker) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Replace system emoji picker")
                            Text("Open \(AppInfo.displayName) on ⌃⌘Space and the \(Image(systemName: "globe")) key.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                            if replacePicker && replaceNeedsLogout {
                                Text("Log out and back in to finish handing over the \(Image(systemName: "globe")) key.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                OnboardingRow { toggle(isOn: $autoUpdates) { Text("Automatic updates") } }
                OnboardingRow(isLast: true) { toggle(isOn: $launchAtLogin) { Text("Start at login") } }
            }
            .font(.system(size: 14))
            .frame(width: 480)
            .padding(.top, 24)
            .entrance(2)
        }
        .onChange(of: replacePicker) { _, on in
            if on {
                SystemEmojiPickerReplacer.shared.replaceSystemPicker()
                replaceNeedsLogout = SystemEmojiPickerReplacer.shared.needsLogoutForGlobe
            } else {
                SystemEmojiPickerReplacer.shared.restoreSystemPicker()
                replaceNeedsLogout = false
            }
        }
        .onChange(of: autoUpdates) { _, on in UpdaterCoordinator.shared.automaticUpdates = on }
        .onChange(of: launchAtLogin) { _, on in LaunchAtLogin.apply(on) }
    }

    /// A `Toggle` sizes its label to fit; this keeps the switches in a column.
    private func toggle<Label: View>(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) -> some View {
        Toggle(isOn: isOn) {
            label()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .tint(OnboardingStyle.green)
    }

    private var swatches: some View {
        HStack(spacing: 3) {
            ForEach(SkinTone.allCases) { item in
                let selected = item == tone
                Button {
                    skinToneRaw = item.rawValue
                } label: {
                    Text(item.swatchEmoji)
                        .font(.system(size: 19))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(OnboardingStyle.greenText.opacity(selected ? 0.18 : 0)))
                        .overlay(Circle().strokeBorder(OnboardingStyle.greenText.opacity(selected ? 1 : 0), lineWidth: 1.5))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(item.displayName)
                .accessibilityLabel(Text(verbatim: item.displayName))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
