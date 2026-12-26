import SwiftUI
import VieTyperCore

/// The input method on this Mac: the three steps to typing with it, the keys that switch between
/// Vietnamese and English, and what it does and does not see.
struct SetupPage: View {
    @Bindable private var store = SettingsStore.shared
    private let inputMethod = InputMethodStatus.shared
    @State private var isConfirmingRemoval = false

    var body: some View {
        Page {
            stepsCard
            switchingCard
            privacyCard
        }
        .alert("Remove the input method?", isPresented: $isConfirmingRemoval) {
            Button("Remove", role: .destructive) { inputMethod.remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes VieTyperIM.app from the Input Methods folder of your Library and takes VieTyper out of your input sources. Your settings, your text shortcuts and this app stay.")
        }
    }

    // MARK: Steps

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(title: "Input method")
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    SetupStep(number: 1, title: "Install", detail: installDetail, state: state(of: .installed), isLast: false) {
                        if inputMethod.stage == .notInstalled {
                            Button("Install") { inputMethod.install() }.quietButton()
                        } else if inputMethod.needsUpdate {
                            Button("Update") { inputMethod.install() }.quietButton()
                        }
                    }
                    SetupStep(number: 2, title: "Turn on", detail: turnOnDetail, state: state(of: .enabled), isLast: false) {
                        if inputMethod.stage == .installed {
                            Button("Turn On") { inputMethod.turnOn() }.quietButton()
                        }
                    }
                    SetupStep(number: 3, title: "Select", detail: selectDetail, state: state(of: .selected), isLast: true) {
                        if inputMethod.stage == .enabled {
                            Button("Switch to VieTyper") { inputMethod.select() }.quietButton()
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 12)
                if let failure = inputMethod.failure {
                    Notice(text: failure, tone: .bad)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                }
                if inputMethod.isInstalled {
                    Theme.line.frame(height: 1)
                    HStack(spacing: 12) {
                        Text("Typing Vietnamese with VieTyper stops when the input method is removed.")
                            .font(.system(size: 12)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Remove Input Method…") { isConfirmingRemoval = true }.quietButton()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
            }
            .cardSurface()
        }
    }

    private func state(of stage: InputMethodStatus.Stage) -> StepState {
        if inputMethod.stage >= stage { return .done }
        return inputMethod.stage.rawValue + 1 == stage.rawValue ? .next : .later
    }

    private var installDetail: Text {
        guard let installed = inputMethod.installedVersion else {
            return Text("Copies the input method into the Input Methods folder of your Library.")
        }
        if inputMethod.needsUpdate, let embedded = inputMethod.embeddedVersion {
            return Text("Version \(installed.description) is installed. This app carries version \(embedded.description).")
        }
        return Text("Version \(installed.description), in the Input Methods folder of your Library.")
    }

    private var turnOnDetail: Text {
        inputMethod.stage >= .enabled
            ? Text("VieTyper is in your list of input sources.")
            : Text("Adds VieTyper to your list of input sources.")
    }

    private var selectDetail: Text {
        inputMethod.stage == .selected
            ? Text("The keys you type go through VieTyper now.")
            : Text("Makes VieTyper the input source in use. You can also choose it from the input menu in the menu bar.")
    }

    // MARK: Switching

    private var switchingCard: some View {
        SettingsCard(title: "Vietnamese and English") {
            SwitchRow(title: "Switch with a shortcut",
                      detail: "Press it in any app to go between Vietnamese and English.",
                      isOn: $store.settings.toggleShortcutEnabled)
            RowDivider()
            ShortcutRecorderRow(
                shortcut: $store.settings.toggleShortcut,
                taken: store.settings.convertShortcut.isUsable ? store.settings.convertShortcut : nil)
                .disabled(!store.settings.toggleShortcutEnabled)
                .opacity(store.settings.toggleShortcutEnabled ? 1 : 0.5)
            RowDivider()
            SwitchRow(title: "Show the language on screen",
                      detail: "A small label by the text cursor says Vietnamese or English each time it changes.",
                      isOn: $store.settings.showsLanguageIndicator)
            RowDivider()
            SettingRow(title: "Leave a word as typed",
                       detail: "Tap this key alone while typing a word to turn it back into the keys you pressed.") {
                Picker("Leave a word as typed", selection: $store.settings.plainWordKey) {
                    Text("Off").tag(PlainWordKey.off)
                    Text("Option (⌥)").tag(PlainWordKey.option)
                    Text("Command (⌘)").tag(PlainWordKey.command)
                    Text("Control (⌃)").tag(PlainWordKey.control)
                }
                .fixedSize()
            }
        }
    }

    // MARK: Privacy

    private var privacyCard: some View {
        SettingsCard(title: "Privacy") {
            fact("hand.raised", "No Accessibility or Input Monitoring permission",
                 "VieTyper is an input source of macOS. The system hands it the keys of the text field you are typing in, and no others. Only typing in place in Windows programs, which is off until you turn it on, asks for the permission to send keys.")
            RowDivider()
            fact("lock", "Nothing you type is stored or sent",
                 "Your settings and text shortcuts stay in a file on this Mac. The only connection VieTyper makes is to look for its own updates.")
        }
    }

    private func fact(_ systemImage: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage).font(.system(size: 15)).foregroundStyle(Theme.accentText)
                .frame(width: 22).padding(.top, 1).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                Text(detail).font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// Where a step of the rail stands.
enum StepState { case done, next, later }

/// One step of the rail: a mark for where it stands, what it is, and the button that does it.
struct SetupStep<Action: View>: View {
    let number: Int
    let title: LocalizedStringKey
    let detail: Text
    let state: StepState
    let isLast: Bool
    @ViewBuilder var action: Action

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                mark
                if !isLast {
                    (state == .done ? Theme.accentText : Theme.line)
                        .frame(width: 2)
                        .frame(minHeight: 18, maxHeight: .infinity)
                        .padding(.vertical, 3)
                }
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(state == .later ? Theme.muted : Theme.text)
                    detail.font(.system(size: 12)).foregroundStyle(Theme.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                action
            }
            .padding(.bottom, isLast ? 0 : 16)
            .frame(minHeight: 26, alignment: .top)
        }
        .accessibilityElement(children: .contain)
    }

    private var mark: some View {
        ZStack {
            switch state {
            case .done:
                Circle().fill(Theme.accent)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
            case .next:
                Circle().strokeBorder(Theme.accentText, lineWidth: 2)
                Text(verbatim: "\(number)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Theme.accentText)
            case .later:
                Circle().strokeBorder(Theme.muted.opacity(0.6), lineWidth: 1.5)
                Text(verbatim: "\(number)").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Theme.muted)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityLabel(state == .done ? Text("Done") : Text("Not done yet"))
    }
}
